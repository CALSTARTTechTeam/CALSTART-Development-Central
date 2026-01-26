@isTest
public class ContentDocumentLinkTriggerTest {
/*
    @TestSetup
    public static void setupData(){
        
        Account newAccount = new Account(
            name = 'dealer',
            shippingStreet = '1 dr',
            shippingCity = 'Bowling Green',
            shippingState = 'KY',
            shippingPostalCode = '42101',
            shippingCountry = 'US'
        );
        insert newAccount;
        
        Opportunity voucherRequest = new Opportunity(
            name = 'vr',
            accountId = newAccount.id,
            operator__c = newAccount.id,
            stageName = 'Pending Submittal',
            closeDate = Date.newInstance( 2020, 02, 01 )
        );
        insert voucherRequest;
        
        Documents_Forms__c doc = new Documents_Forms__c(
            Document_Name__c = 'Signed Final Invoice',
            Status__c = 'Waiting for Upload'
        );
        insert doc;
    }
*/   
    @isTest(SeeAllData=true)
    public static void test_updateOpp(){
        Account acc = new Account(Name = 'Test Account');
        insert acc;
        System.assertNotEquals(
            null,
            ContentDocumentLinkTriggerHelper.VoucherRecordTypeId,
            'Missing Voucher Process record type id'
        );
        Opportunity voucherRequest = buildOpportunityWithRecordType(ContentDocumentLinkTriggerHelper.VoucherRecordTypeId, acc.Id);
        Voucher__c voucher = [Select Id From Voucher__c LIMIT 1]; //Sample Voucher   
        Blob body = Blob.valueOf( 'text' ); //Sample file text
        
        //Sample File
        ContentVersion newFile = new ContentVersion(
            title = 'test',
            versionData = body,
            pathOnClient = 'test'
        );
        insert newFile;
        newFile = [ SELECT contentDocumentId, title, pathOnClient FROM ContentVersion where id = :newFile.id LIMIT 1 ];

        
        Voucher_Documents__c newDoc = new Voucher_Documents__c(
            Document_Name__c = 'Signed Final Invoice',
            Status__c = 'Waiting for Upload',
            Voucher__c = voucher.Id,
            Voucher_Request__c = voucherRequest.Id
        );
        Voucher_Documents__c newDoc2 = new Voucher_Documents__c(
            Document_Name__c = 'Proof of Sale Doc (PO, LOI, Other)',
            Status__c = 'Waiting for Upload',
            Voucher_Request__c = voucherRequest.Id
        );
        insert new List<Voucher_Documents__c>{newDoc, newDoc2}; 
            
        Voucher_Documents__c doc = [SELECT Id, Status__c From Voucher_Documents__c Where Id = :newDoc.Id LIMIT 1];
        Voucher_Documents__c doc2 = [SELECT Id, Status__c From Voucher_Documents__c Where Id = :newDoc2.Id LIMIT 1];
        ContentDocumentLink cdl = new ContentDocumentLink(
            linkedEntityId = doc.id, //File Created from Voucher Request
            contentDocumentId = newFile.contentDocumentId,
            shareType = 'V'
        );
        ContentDocumentLink cdl2 = new ContentDocumentLink(
            linkedEntityId = doc2.id,
            contentDocumentId = newFile.contentDocumentId,
            shareType = 'V'
        );

        Test.startTest();
        insert cdl;
        insert cdl2;
        Test.stopTest();
        
        doc = [SELECT Id, Status__c From Voucher_Documents__c Where Id = :newDoc.Id LIMIT 1];
        doc2 = [SELECT Id, Status__c From Voucher_Documents__c Where Id = :newDoc2.Id LIMIT 1];
        voucherRequest = [ SELECT Id, Purchase_Order_Uploaded__c FROM Opportunity WHERE Id = :voucherRequest.Id ];
        Set<Id> docIds = new Set<Id>{ doc.Id, doc2.Id };
        Integer linkCount = [
            SELECT COUNT()
            FROM ContentDocumentLink
            WHERE LinkedEntityId IN :docIds
        ];
        System.assertEquals(2, linkCount, 'ContentDocumentLinks should exist for voucher docs');
        
    }

    private static Opportunity buildOpportunityWithRecordType(Id recordTypeId, Id accountId) {
        Opportunity opp = new Opportunity(
            Name = 'Test Opp',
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
}
