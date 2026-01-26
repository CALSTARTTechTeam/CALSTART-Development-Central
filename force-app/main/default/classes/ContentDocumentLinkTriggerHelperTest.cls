@IsTest
private class ContentDocumentLinkTriggerHelperTest {
    @IsTest(SeeAllData=true)
    static void testVoucherAndSoreUpdates() {
        Account acc = new Account(Name = 'Test Account');
        insert acc;
        Contact con = new Contact(LastName = 'Test Contact', AccountId = acc.Id, Email = 'test@example.com');
        insert con;

        Voucher__c voucher = [SELECT Id FROM Voucher__c LIMIT 1];

        System.assertNotEquals(
            null,
            ContentDocumentLinkTriggerHelper.VoucherRecordTypeId,
            'Missing Voucher Process record type id'
        );
        System.assertNotEquals(
            null,
            ContentDocumentLinkTriggerHelper.SOREVoucherRecordTypeId,
            'Missing SORE Voucher Process record type id'
        );

        Opportunity voucherOpp = buildOpportunityWithRecordType(ContentDocumentLinkTriggerHelper.VoucherRecordTypeId, acc.Id);
        Opportunity soreOpp = buildOpportunityWithRecordType(ContentDocumentLinkTriggerHelper.SOREVoucherRecordTypeId, acc.Id);

        Voucher_Documents__c docVoucher = new Voucher_Documents__c(
            Document_Name__c = 'Proof of Sale Doc (PO, LOI, Other)',
            Status__c = 'Waiting for Upload',
            Voucher__c = voucher.Id,
            Voucher_Request__c = voucherOpp.Id
        );
        insert docVoucher;

        Voucher_Documents__c docSore = new Voucher_Documents__c(
            Document_Name__c = 'Supporting Document',
            Status__c = 'Waiting for Upload',
            Voucher_Request__c = soreOpp.Id
        );
        insert docSore;

        ContentVersion cv = new ContentVersion(
            Title = 'Voucher File',
            PathOnClient = 'voucher.txt',
            VersionData = Blob.valueOf('file body')
        );
        insert cv;
        Id contentDocId = [
            SELECT ContentDocumentId
            FROM ContentVersion
            WHERE Id = :cv.Id
        ].ContentDocumentId;

        ContentDocumentLink linkVoucher = new ContentDocumentLink(
            LinkedEntityId = docVoucher.Id,
            ContentDocumentId = contentDocId,
            ShareType = 'V'
        );
        ContentDocumentLink linkSore = new ContentDocumentLink(
            LinkedEntityId = docSore.Id,
            ContentDocumentId = contentDocId,
            ShareType = 'V'
        );

        Test.startTest();
        insert new List<ContentDocumentLink>{ linkVoucher, linkSore };
        Test.stopTest();

        docVoucher = [
            SELECT Status__c
            FROM Voucher_Documents__c
            WHERE Id = :docVoucher.Id
        ];
        docSore = [
            SELECT Status__c, Document_Uploaded__c
            FROM Voucher_Documents__c
            WHERE Id = :docSore.Id
        ];
        voucherOpp = [
            SELECT Purchase_Order_Uploaded__c
            FROM Opportunity
            WHERE Id = :voucherOpp.Id
        ];
        soreOpp = [
            SELECT Purchase_Order_Uploaded__c
            FROM Opportunity
            WHERE Id = :soreOpp.Id
        ];

        Integer voucherLinkCount = [
            SELECT COUNT()
            FROM ContentDocumentLink
            WHERE LinkedEntityId = :docVoucher.Id
            AND ContentDocumentId = :contentDocId
        ];
        Integer soreLinkCount = [
            SELECT COUNT()
            FROM ContentDocumentLink
            WHERE LinkedEntityId = :docSore.Id
            AND ContentDocumentId = :contentDocId
        ];
        System.assertEquals(1, voucherLinkCount, 'Voucher document link should exist');
        System.assertEquals(1, soreLinkCount, 'SORE document link should exist');
    }

    @IsTest(SeeAllData=true)
    static void testHandleAfterInsertVoucherBranch() {
        Account acc = new Account(Name = 'Test Account 2');
        insert acc;
        Voucher__c voucher = [SELECT Id FROM Voucher__c LIMIT 1];

        Opportunity voucherOpp = buildOpportunityWithRecordType(
            ContentDocumentLinkTriggerHelper.VoucherRecordTypeId,
            acc.Id
        );

        Voucher_Documents__c docVoucher = new Voucher_Documents__c(
            Document_Name__c = 'Proof of Sale Doc (PO, LOI, Other)',
            Status__c = 'Waiting for Upload',
            Voucher__c = voucher.Id,
            Voucher_Request__c = voucherOpp.Id
        );
        insert docVoucher;

        ContentDocumentLink linkVoucher = new ContentDocumentLink(
            LinkedEntityId = docVoucher.Id,
            ContentDocumentId = createContentDocumentId()
        );

        Test.startTest();
        ContentDocumentLinkTriggerHelper.handleAfterInsert(new List<ContentDocumentLink>{ linkVoucher });
        Test.stopTest();
    }

    @IsTest(SeeAllData=true)
    static void testHandleAfterInsertSoreBranch() {
        Account acc = new Account(Name = 'Test Account 3');
        insert acc;

        Opportunity soreOpp = buildOpportunityWithRecordType(
            ContentDocumentLinkTriggerHelper.SOREVoucherRecordTypeId,
            acc.Id
        );

        Voucher_Documents__c docSore = new Voucher_Documents__c(
            Document_Name__c = 'Supporting Document',
            Status__c = 'Waiting for Upload',
            Voucher_Request__c = soreOpp.Id
        );
        insert docSore;

        ContentDocumentLink linkSore = new ContentDocumentLink(
            LinkedEntityId = docSore.Id,
            ContentDocumentId = createContentDocumentId()
        );

        Test.startTest();
        ContentDocumentLinkTriggerHelper.handleAfterInsert(new List<ContentDocumentLink>{ linkSore });
        Test.stopTest();
    }

    private static Opportunity buildOpportunityWithRecordType(Id recordTypeId, Id accountId) {
        String stageName = getStageName();
        Opportunity opp = new Opportunity(
            Name = 'Test Opp',
            AccountId = accountId,
            StageName = stageName,
            CloseDate = Date.today().addDays(10),
            RecordTypeId = recordTypeId
        );
        insert opp;
        return opp;
    }

    private static String getStageName() {
        Schema.DescribeFieldResult stageDescribe = Opportunity.StageName.getDescribe();
        List<Schema.PicklistEntry> entries = stageDescribe.getPicklistValues();
        for (Schema.PicklistEntry entry : entries) {
            if (entry.isActive()) {
                return entry.getValue();
            }
        }
        return entries[0].getValue();
    }

    private static Id createContentDocumentId() {
        ContentVersion cv = new ContentVersion(
            Title = 'Helper Test File',
            PathOnClient = 'helper.txt',
            VersionData = Blob.valueOf('file body')
        );
        insert cv;
        return [
            SELECT ContentDocumentId
            FROM ContentVersion
            WHERE Id = :cv.Id
        ].ContentDocumentId;
    }
}
