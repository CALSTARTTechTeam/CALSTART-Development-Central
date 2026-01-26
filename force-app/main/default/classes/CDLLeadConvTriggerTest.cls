@IsTest
private class CDLLeadConvTriggerTest {
    @IsTest
    static void testLeadFileLinkedAfterConversion() {
        User adminUser = createAdminUser();

        System.runAs(adminUser) {
            Lead lead = new Lead(
                LastName = 'File Lead',
                Company = 'TestCo',
                Status = getOpenLeadStatus(),
                PostalCode = '12345',
                Country = 'United States',
                CountryCode = 'US'
            );
            insert lead;

            ContentVersion cv = new ContentVersion();
            cv.Title = 'Lead File';
            cv.PathOnClient = 'LeadFile.txt';
            cv.VersionData = Blob.valueOf('file body');
            cv.FirstPublishLocationId = lead.Id;
            insert cv;

            Id contentDocId = [
                SELECT ContentDocumentId
                FROM ContentVersion
                WHERE Id = :cv.Id
            ].ContentDocumentId;

            ContentDocumentLink leadLink = [
                SELECT Id, ContentDocumentId, LinkedEntityId, ShareType, Visibility
                FROM ContentDocumentLink
                WHERE LinkedEntityId = :lead.Id
                AND ContentDocumentId = :contentDocId
                LIMIT 1
            ];

            Database.LeadConvert lc = new Database.LeadConvert();
            lc.setLeadId(lead.Id);
            lc.setConvertedStatus(getConvertedStatus());
            lc.setDoNotCreateOpportunity(true);
            Database.convertLead(lc);

            lead = [SELECT Id, ConvertedContactId FROM Lead WHERE Id = :lead.Id];
            System.assertNotEquals(null, lead.ConvertedContactId, 'Converted contact should exist');

            // Invoke helper after conversion since linking to converted Leads can fail in tests.
            ContentDocumentLinkTriggerHelper.handleAfterInsert(new List<ContentDocumentLink>{ leadLink });

            Integer linkCount = [
                SELECT COUNT()
                FROM ContentDocumentLink
                WHERE LinkedEntityId = :lead.ConvertedContactId
                AND ContentDocumentId = :contentDocId
            ];
            System.assertEquals(1, linkCount, 'Contact should be linked to the lead file');
        }
    }

    @IsTest(SeeAllData=true)
    static void testVoucherAndSoreBranches() {
        Account acc = new Account(Name = 'Helper Coverage Account');
        insert acc;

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

        Voucher__c voucher = [SELECT Id FROM Voucher__c LIMIT 1];
        Opportunity voucherOpp = buildOpportunityWithRecordType(
            ContentDocumentLinkTriggerHelper.VoucherRecordTypeId,
            acc.Id
        );
        Opportunity soreOpp = buildOpportunityWithRecordType(
            ContentDocumentLinkTriggerHelper.SOREVoucherRecordTypeId,
            acc.Id
        );

        Voucher_Documents__c docVoucher = new Voucher_Documents__c(
            Document_Name__c = 'Proof of Sale Doc (PO, LOI, Other)',
            Status__c = 'Waiting for Upload',
            Voucher__c = voucher.Id,
            Voucher_Request__c = voucherOpp.Id
        );
        Voucher_Documents__c docSore = new Voucher_Documents__c(
            Document_Name__c = 'Supporting Document',
            Status__c = 'Waiting for Upload',
            Voucher_Request__c = soreOpp.Id
        );
        insert new List<Voucher_Documents__c>{ docVoucher, docSore };

        Id contentDocId = createContentDocumentId();
        ContentDocumentLink linkVoucher = new ContentDocumentLink(
            LinkedEntityId = docVoucher.Id,
            ContentDocumentId = contentDocId
        );
        ContentDocumentLink linkSore = new ContentDocumentLink(
            LinkedEntityId = docSore.Id,
            ContentDocumentId = contentDocId
        );

        Test.startTest();
        ContentDocumentLinkTriggerHelper.handleAfterInsert(new List<ContentDocumentLink>{ linkVoucher, linkSore });
        Test.stopTest();
    }

    @IsTest(SeeAllData=true)
    static void testVoucherDocBranchesCoverage() {
        Account acc = new Account(Name = 'Voucher Coverage Account');
        insert acc;

        System.assertNotEquals(
            null,
            ContentDocumentLinkTriggerHelper.VoucherRecordTypeId,
            'Missing Voucher Process record type id'
        );

        Voucher__c voucher = [SELECT Id FROM Voucher__c LIMIT 1];
        Opportunity voucherOpp = buildOpportunityWithRecordType(
            ContentDocumentLinkTriggerHelper.VoucherRecordTypeId,
            acc.Id
        );

        Voucher_Documents__c proofDoc = new Voucher_Documents__c(
            Document_Name__c = 'Proof of Sale Doc (PO, LOI, Other)',
            Status__c = 'Waiting for Upload',
            Voucher__c = voucher.Id,
            Voucher_Request__c = voucherOpp.Id
        );
        Voucher_Documents__c otherDoc = new Voucher_Documents__c(
            Document_Name__c = 'Signed Final Invoice',
            Status__c = 'Waiting for Upload',
            Voucher__c = voucher.Id,
            Voucher_Request__c = voucherOpp.Id
        );
        insert new List<Voucher_Documents__c>{ proofDoc, otherDoc };

        ContentDocumentLink linkProof = new ContentDocumentLink(
            LinkedEntityId = proofDoc.Id,
            ContentDocumentId = createContentDocumentId()
        );
        ContentDocumentLink linkOther = new ContentDocumentLink(
            LinkedEntityId = otherDoc.Id,
            ContentDocumentId = createContentDocumentId()
        );
        ContentDocumentLink linkNonDoc = new ContentDocumentLink(
            LinkedEntityId = acc.Id,
            ContentDocumentId = createContentDocumentId()
        );

        Test.startTest();
        ContentDocumentLinkTriggerHelper.handleAfterInsert(
            new List<ContentDocumentLink>{ linkProof, linkOther, linkNonDoc }
        );
        Test.stopTest();
    }

    @IsTest(SeeAllData=true)
    static void testSoreOppUpdateBranchCoverage() {
        Account acc = new Account(Name = 'SORE Coverage Account');
        insert acc;

        System.assertNotEquals(
            null,
            ContentDocumentLinkTriggerHelper.SOREVoucherRecordTypeId,
            'Missing SORE Voucher Process record type id'
        );

        Opportunity soreOpp = buildOpportunityWithRecordType(
            ContentDocumentLinkTriggerHelper.SOREVoucherRecordTypeId,
            acc.Id
        );

        Voucher_Documents__c pendingDoc = new Voucher_Documents__c(
            Document_Name__c = 'Pending Doc',
            Status__c = 'Pending Review',
            Voucher_Request__c = soreOpp.Id
        );
        Voucher_Documents__c uploadDoc = new Voucher_Documents__c(
            Document_Name__c = 'Supporting Document',
            Status__c = 'Waiting for Upload',
            Voucher_Request__c = soreOpp.Id
        );
        insert new List<Voucher_Documents__c>{ pendingDoc, uploadDoc };

        ContentDocumentLink linkSore = new ContentDocumentLink(
            LinkedEntityId = uploadDoc.Id,
            ContentDocumentId = createContentDocumentId()
        );

        Test.startTest();
        ContentDocumentLinkTriggerHelper.handleAfterInsert(new List<ContentDocumentLink>{ linkSore });
        Test.stopTest();
    }

    @IsTest
    static void testCopyLeadFilesSkipsExistingLink() {
        User adminUser = createAdminUser();

        System.runAs(adminUser) {
            Lead convertedLead = new Lead(
                LastName = 'Converted Lead',
                Company = 'TestCo',
                Status = getOpenLeadStatus(),
                PostalCode = '12345',
                Country = 'United States',
                CountryCode = 'US'
            );
            insert convertedLead;

            Lead openLead = new Lead(
                LastName = 'Open Lead',
                Company = 'TestCo',
                Status = getOpenLeadStatus(),
                PostalCode = '12345',
                Country = 'United States',
                CountryCode = 'US'
            );
            insert openLead;

            Database.LeadConvert lc = new Database.LeadConvert();
            lc.setLeadId(convertedLead.Id);
            lc.setConvertedStatus(getConvertedStatus());
            lc.setDoNotCreateOpportunity(true);
            Database.convertLead(lc);

            convertedLead = [SELECT Id, ConvertedContactId FROM Lead WHERE Id = :convertedLead.Id];
            System.assertNotEquals(null, convertedLead.ConvertedContactId, 'Converted contact should exist');

            Id contentDocId = createContentDocumentId();

            ContentDocumentLink contactLink = new ContentDocumentLink(
                LinkedEntityId = convertedLead.ConvertedContactId,
                ContentDocumentId = contentDocId,
                ShareType = 'V',
                Visibility = 'AllUsers'
            );
            insert contactLink;

            ContentDocumentLink leadLinkConverted = new ContentDocumentLink(
                LinkedEntityId = convertedLead.Id,
                ContentDocumentId = contentDocId
            );
            ContentDocumentLink leadLinkOpen = new ContentDocumentLink(
                LinkedEntityId = openLead.Id,
                ContentDocumentId = contentDocId
            );

            ContentDocumentLinkTriggerHelper.handleAfterInsert(
                new List<ContentDocumentLink>{ leadLinkConverted, leadLinkOpen }
            );

            Integer linkCount = [
                SELECT COUNT()
                FROM ContentDocumentLink
                WHERE LinkedEntityId = :convertedLead.ConvertedContactId
                AND ContentDocumentId = :contentDocId
            ];
            System.assertEquals(1, linkCount, 'Contact should only have one link to the file');
        }
    }

    private static String getOpenLeadStatus() {
        List<LeadStatus> openStatuses = [
            SELECT MasterLabel
            FROM LeadStatus
            WHERE IsConverted = false
            ORDER BY SortOrder
            LIMIT 1
        ];
        System.assert(!openStatuses.isEmpty(), 'Org must have a non-converted LeadStatus');
        return openStatuses[0].MasterLabel;
    }

    private static String getConvertedStatus() {
        List<LeadStatus> statuses = [
            SELECT MasterLabel
            FROM LeadStatus
            WHERE IsConverted = true
            ORDER BY SortOrder DESC
            LIMIT 1
        ];
        System.assert(!statuses.isEmpty(), 'Org must have a converted LeadStatus');
        return statuses[0].MasterLabel;
    }

    private static User createAdminUser() {
        Profile adminProfile = [
            SELECT Id
            FROM Profile
            WHERE Name = 'System Administrator'
            LIMIT 1
        ];
        User u = new User(
            FirstName = 'Test',
            LastName = 'Admin',
            Alias = 'tadmin',
            Email = 'testadmin@example.com',
            Username = 'testadmin+' + String.valueOf(DateTime.now().getTime()) + '@example.com',
            ProfileId = adminProfile.Id,
            TimeZoneSidKey = 'America/Los_Angeles',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US'
        );
        insert u;
        return u;
    }

    private static Opportunity buildOpportunityWithRecordType(Id recordTypeId, Id accountId) {
        Opportunity opp = new Opportunity(
            Name = 'Coverage Opp',
            AccountId = accountId,
            StageName = getStageName(),
            CloseDate = Date.today().addDays(10),
            RecordTypeId = recordTypeId
        );
        if (Schema.SObjectType.Opportunity.fields.getMap().containsKey('Operator__c')) {
            opp.put('Operator__c', accountId);
        }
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
            Title = 'Coverage File',
            PathOnClient = 'coverage.txt',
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
