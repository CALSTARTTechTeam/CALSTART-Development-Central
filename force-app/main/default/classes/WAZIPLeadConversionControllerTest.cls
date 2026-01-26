@IsTest
private class WAZIPLeadConversionControllerTest {
    private static Group cachedWazipQueue;

    @IsTest
    static void testEmailMatchWithTinDisambiguationAndNormalization() {
        // Arrange: two accounts/contacts share email, one matches TIN.
        Account acctA = buildAccount('Match Account', '123-45-6789', null);
        Account acctB = buildAccount('Other Account', '98-7654321', null);
        insert new List<Account>{ acctA, acctB };

        Contact c1 = buildContact(acctA.Id, 'shared@test.com');
        Contact c2 = buildContact(acctB.Id, 'shared@test.com');
        insert new List<Contact>{ c1, c2 };

        Lead l = buildLead('shared@test.com', '12 345-6789', null);
        insert l;

        WAZIPLeadConversionController.Request req = new WAZIPLeadConversionController.Request();
        req.lead = l;

        Test.startTest();
        List<WAZIPLeadConversionController.Result> results = WAZIPLeadConversionController.convertWAZIPLeads(
            new List<WAZIPLeadConversionController.Request>{ req }
        );
        Test.stopTest();

        // Assert: matched by TIN and normalized on lead.
        System.assertEquals(1, results.size(), 'One result expected');
        System.assertEquals(true, results[0].success, 'Conversion should succeed');
        System.assertEquals(acctA.Id, results[0].accountId, 'Should match by TIN');
        System.assertEquals(c1.Id, results[0].contactId, 'Should match correct contact');
        Lead refreshedLead = [SELECT TIN__c FROM Lead WHERE Id = :l.Id];
        System.assertEquals('12-3456789', refreshedLead.TIN__c, 'Lead TIN should be normalized');
    }

    @IsTest
    static void testAccountMatchByUbiCreatesContact() {
        // Arrange: account match by UBI should create a contact.
        Account acct = buildAccount('UBI Account', null, '987654321');
        insert acct;

        Lead l = buildLead(null, null, '98-765 4321');
        insert l;

        WAZIPLeadConversionController.Request req = new WAZIPLeadConversionController.Request();
        req.lead = l;

        Test.startTest();
        List<WAZIPLeadConversionController.Result> results = WAZIPLeadConversionController.convertWAZIPLeads(
            new List<WAZIPLeadConversionController.Request>{ req }
        );
        Test.stopTest();

        // Assert: account matched, contact created, lead UBI normalized.
        System.assertEquals(1, results.size(), 'One result expected');
        System.assertEquals(true, results[0].success, 'Conversion should succeed');
        System.assertEquals(acct.Id, results[0].accountId, 'Should match account by UBI');
        System.assertNotEquals(null, results[0].contactId, 'Should create a contact');

        Lead refreshedLead = [SELECT Unique_Business_Identifier_UBI__c FROM Lead WHERE Id = :l.Id];
        System.assertEquals('987-654-321', refreshedLead.Unique_Business_Identifier_UBI__c, 'Lead UBI should be normalized');
    }

    @IsTest
    static void testNoMatchesCreatesAccountAndContact() {
        // Arrange: no matches should create both account and contact.
        Lead l = buildLead('nomatch@test.com', '11-2233445', '111-222-333');
        insert l;

        WAZIPLeadConversionController.Request req = new WAZIPLeadConversionController.Request();
        req.lead = l;

        Test.startTest();
        List<WAZIPLeadConversionController.Result> results = WAZIPLeadConversionController.convertWAZIPLeads(
            new List<WAZIPLeadConversionController.Request>{ req }
        );
        Test.stopTest();

        System.assertEquals(1, results.size(), 'One result expected');
        System.assertEquals(true, results[0].success, 'Conversion should succeed');
        System.assertNotEquals(null, results[0].accountId, 'Should create account');
        System.assertNotEquals(null, results[0].contactId, 'Should create contact');
    }

    @IsTest
    static void testMultipleEmailMatchesDisambiguateByUbi() {
        // Arrange: two contacts share email, disambiguate by UBI.
        Account acctA = buildAccount('UBI Match A', null, '987654321');
        Account acctB = buildAccount('UBI Match B', null, '123456789');
        insert new List<Account>{ acctA, acctB };

        Contact c1 = buildContact(acctA.Id, 'multiubi@test.com');
        Contact c2 = buildContact(acctB.Id, 'multiubi@test.com');
        insert new List<Contact>{ c1, c2 };

        Lead l = buildLead('multiubi@test.com', null, '987-654-321');
        insert l;

        WAZIPLeadConversionController.Request req = new WAZIPLeadConversionController.Request();
        req.lead = l;

        Test.startTest();
        List<WAZIPLeadConversionController.Result> results = WAZIPLeadConversionController.convertWAZIPLeads(
            new List<WAZIPLeadConversionController.Request>{ req }
        );
        Test.stopTest();

        // Assert: UBI disambiguation selects the expected contact.
        System.assertEquals(1, results.size(), 'One result expected');
        System.assertEquals(true, results[0].success, 'Conversion should succeed');
        System.assertEquals(acctA.Id, results[0].accountId, 'Should match by UBI');
        System.assertEquals(c1.Id, results[0].contactId, 'Should match correct contact');
    }

    @IsTest
    static void testMultipleEmailMatchesDisambiguateByTinAndUbi() {
        // Arrange: two contacts share email, disambiguate by TIN + UBI.
        Account acctA = buildAccount('Both Match A', '12-3456789', '987654321');
        Account acctB = buildAccount('Both Match B', '98-7654321', '111222333');
        insert new List<Account>{ acctA, acctB };

        Contact c1 = buildContact(acctA.Id, 'multiboth@test.com');
        Contact c2 = buildContact(acctB.Id, 'multiboth@test.com');
        insert new List<Contact>{ c1, c2 };

        Lead l = buildLead('multiboth@test.com', '12 345 6789', '987-654-321');
        insert l;

        WAZIPLeadConversionController.Request req = new WAZIPLeadConversionController.Request();
        req.lead = l;

        Test.startTest();
        List<WAZIPLeadConversionController.Result> results = WAZIPLeadConversionController.convertWAZIPLeads(
            new List<WAZIPLeadConversionController.Request>{ req }
        );
        Test.stopTest();

        System.assertEquals(1, results.size(), 'One result expected');
        System.assertEquals(true, results[0].success, 'Conversion should succeed');
        System.assertEquals(acctA.Id, results[0].accountId, 'Should match by TIN and UBI');
        System.assertEquals(c1.Id, results[0].contactId, 'Should match correct contact');
    }

    @IsTest
    static void testMultipleAccountMatchesDisambiguateByTinAndUbi() {
        // Arrange: multiple accounts share TIN, disambiguate by UBI.
        Account acctA = buildAccount('TIN Shared A', '12-3456789', '987654321');
        Account acctB = buildAccount('TIN Shared B', '123456789', '111222333');
        insert new List<Account>{ acctA, acctB };

        Lead l = buildLead('noemail@test.com', '12 345 6789', '987-654-321');
        insert l;

        WAZIPLeadConversionController.Request req = new WAZIPLeadConversionController.Request();
        req.lead = l;

        Test.startTest();
        List<WAZIPLeadConversionController.Result> results = WAZIPLeadConversionController.convertWAZIPLeads(
            new List<WAZIPLeadConversionController.Request>{ req }
        );
        Test.stopTest();

        System.assertEquals(1, results.size(), 'One result expected');
        System.assertEquals(true, results[0].success, 'Conversion should succeed');
        System.assertEquals(acctA.Id, results[0].accountId, 'Should match by TIN and UBI');
        System.assertNotEquals(null, results[0].contactId, 'Should create a contact');
    }

    @IsTest
    static void testNewRecordsAssignedToWazipQueue() {
        Group queue = createWazipQueue();

        Lead l = buildLead('queueassign@test.com', '11-2233445', '111-222-333');
        insert l;

        WAZIPLeadConversionController.Request req = new WAZIPLeadConversionController.Request();
        req.lead = l;

        Test.startTest();
        List<WAZIPLeadConversionController.Result> results = WAZIPLeadConversionController.convertWAZIPLeads(
            new List<WAZIPLeadConversionController.Request>{ req }
        );
        Test.stopTest();

        System.assertEquals(1, results.size(), 'One result expected');
        System.assertEquals(true, results[0].success, 'Conversion should succeed');

        Account createdAccount = [SELECT OwnerId FROM Account WHERE Id = :results[0].accountId];
        Contact createdContact = [SELECT OwnerId FROM Contact WHERE Id = :results[0].contactId];
        if (isQueueTargetTypeAllowed('Account') && hasQueueTarget(queue.Id, 'Account')) {
            System.assertEquals(queue.Id, createdAccount.OwnerId, 'Account should be owned by the WAZIP queue');
        }
        if (isQueueTargetTypeAllowed('Contact') && hasQueueTarget(queue.Id, 'Contact')) {
            System.assertEquals(queue.Id, createdContact.OwnerId, 'Contact should be owned by the WAZIP queue');
        }
    }

    @IsTest
    static void testDealerEntityTypeFiltersRecordTypes() {
        Id dealerAccountRt = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName().get('Dealerships').getRecordTypeId();
        Id otherAccountRt = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName().get('Other').getRecordTypeId();
        Id dealerContactRt = Schema.SObjectType.Contact.getRecordTypeInfosByDeveloperName().get('WDOT_Dealer').getRecordTypeId();
        Id otherContactRt = Schema.SObjectType.Contact.getRecordTypeInfosByDeveloperName().get('Other').getRecordTypeId();

        Account dealerAcct = buildAccount('Dealer Account', '12-3456789', null, dealerAccountRt);
        Account otherAcct = buildAccount('Other Account', '12-3456789', null, otherAccountRt);
        insert new List<Account>{ dealerAcct, otherAcct };

        Contact dealerContact = buildContact(dealerAcct.Id, 'dealerfilter@test.com', dealerContactRt);
        Contact otherContact = buildContact(otherAcct.Id, 'dealerfilter@test.com', otherContactRt);
        insert new List<Contact>{ dealerContact, otherContact };

        Lead l = buildLead('dealerfilter@test.com', '12 345 6789', null, 'Dealer');
        insert l;

        WAZIPLeadConversionController.Request req = new WAZIPLeadConversionController.Request();
        req.lead = l;

        Test.startTest();
        List<WAZIPLeadConversionController.Result> results = WAZIPLeadConversionController.convertWAZIPLeads(
            new List<WAZIPLeadConversionController.Request>{ req }
        );
        Test.stopTest();

        System.assertEquals(1, results.size(), 'One result expected');
        System.assertEquals(true, results[0].success, 'Conversion should succeed');
        System.assertEquals(dealerAcct.Id, results[0].accountId, 'Should match dealership account');
        System.assertEquals(dealerContact.Id, results[0].contactId, 'Should match WDOT Dealer contact');
    }

    @IsTest
    static void testPurchaserEntityTypeFiltersRecordTypes() {
        Id dealerAccountRt = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName().get('Dealerships').getRecordTypeId();
        Id otherAccountRt = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName().get('Other').getRecordTypeId();
        Id dealerContactRt = Schema.SObjectType.Contact.getRecordTypeInfosByDeveloperName().get('WDOT_Dealer').getRecordTypeId();
        Id otherContactRt = Schema.SObjectType.Contact.getRecordTypeInfosByDeveloperName().get('Other').getRecordTypeId();

        Account dealerAcct = buildAccount('Dealer Account', '98-7654321', null, dealerAccountRt);
        Account otherAcct = buildAccount('Other Account', '98-7654321', null, otherAccountRt);
        insert new List<Account>{ dealerAcct, otherAcct };

        Contact dealerContact = buildContact(dealerAcct.Id, 'purchaserfilter@test.com', dealerContactRt);
        Contact otherContact = buildContact(otherAcct.Id, 'purchaserfilter@test.com', otherContactRt);
        insert new List<Contact>{ dealerContact, otherContact };

        Lead l = buildLead('purchaserfilter@test.com', '98 765 4321', null, 'Purchaser');
        insert l;

        WAZIPLeadConversionController.Request req = new WAZIPLeadConversionController.Request();
        req.lead = l;

        Test.startTest();
        List<WAZIPLeadConversionController.Result> results = WAZIPLeadConversionController.convertWAZIPLeads(
            new List<WAZIPLeadConversionController.Request>{ req }
        );
        Test.stopTest();

        System.assertEquals(1, results.size(), 'One result expected');
        System.assertEquals(true, results[0].success, 'Conversion should succeed');
        System.assertEquals(otherAcct.Id, results[0].accountId, 'Should match Other account');
        System.assertEquals(otherContact.Id, results[0].contactId, 'Should match Other contact');
    }

    @IsTest
    static void testAlreadyConvertedLead() {
        // Arrange: convert a lead once, then re-run conversion.
        Lead l = buildLead('converted@test.com', null, null);
        insert l;

        Database.LeadConvert lc = new Database.LeadConvert();
        lc.setLeadId(l.Id);
        lc.setConvertedStatus(getConvertedStatus());
        lc.setDoNotCreateOpportunity(true);
        Database.convertLead(lc);

        WAZIPLeadConversionController.Request req = new WAZIPLeadConversionController.Request();
        req.lead = l;

        Test.startTest();
        List<WAZIPLeadConversionController.Result> results = WAZIPLeadConversionController.convertWAZIPLeads(
            new List<WAZIPLeadConversionController.Request>{ req }
        );
        Test.stopTest();

        System.assertEquals(1, results.size(), 'One result expected');
        System.assertEquals(true, results[0].success, 'Already converted treated as success');
        System.assertEquals('Lead already converted.', results[0].message);
    }

    @IsTest
    static void testLeadFilesCopiedToContact() {
        // Arrange: attach a file to the lead, then convert.
        Lead l = buildLead('files@test.com', null, null);
        insert l;

        ContentVersion cv = new ContentVersion();
        cv.Title = 'Lead File';
        cv.PathOnClient = 'LeadFile.txt';
        cv.VersionData = Blob.valueOf('file body');
        cv.FirstPublishLocationId = l.Id;
        insert cv;

        WAZIPLeadConversionController.Request req = new WAZIPLeadConversionController.Request();
        req.lead = l;

        Test.startTest();
        List<WAZIPLeadConversionController.Result> results = WAZIPLeadConversionController.convertWAZIPLeads(
            new List<WAZIPLeadConversionController.Request>{ req }
        );
        Test.stopTest();

        System.assertEquals(1, results.size(), 'One result expected');
        System.assertEquals(true, results[0].success, 'Conversion should succeed');
        System.assertNotEquals(null, results[0].contactId, 'Contact should exist');

        Id contentDocId = [
            SELECT ContentDocumentId
            FROM ContentVersion
            WHERE Id = :cv.Id
        ].ContentDocumentId;
        Integer linkCount = [
            SELECT COUNT()
            FROM ContentDocumentLink
            WHERE LinkedEntityId = :results[0].contactId
            AND ContentDocumentId = :contentDocId
        ];
        System.assertEquals(1, linkCount, 'Contact should be linked to the lead file');
    }

    @IsTest
    static void testSkipDmlPath() {
        // Arrange: use test override to bypass DML paths.
        Lead l = buildLead('skipdml@test.com', null, null);
        insert l;

        WAZIPLeadConversionController.Request req = new WAZIPLeadConversionController.Request();
        req.lead = l;

        Test.startTest();
        WAZIPLeadConversionController.testModeOverride = true;
        List<WAZIPLeadConversionController.Result> results = WAZIPLeadConversionController.convertWAZIPLeads(
            new List<WAZIPLeadConversionController.Request>{ req }
        );
        WAZIPLeadConversionController.testModeOverride = false;
        Test.stopTest();

        System.assertEquals(1, results.size(), 'One result expected');
        System.assertEquals(true, results[0].success, 'Skip DML path should succeed');
        System.assertEquals('Lead conversion skipped in tests.', results[0].message);
    }

    @IsTest
    static void testNullRequestHandling() {
        // Arrange/Assert: null request list returns empty results.
        Test.startTest();
        List<WAZIPLeadConversionController.Result> emptyResults = WAZIPLeadConversionController.convertWAZIPLeads(null);
        Test.stopTest();
        System.assertEquals(0, emptyResults.size(), 'Null requests should return empty list');

        // Arrange/Assert: missing lead returns a failure result.
        WAZIPLeadConversionController.Request req = new WAZIPLeadConversionController.Request();
        req.lead = null;
        List<WAZIPLeadConversionController.Result> results = WAZIPLeadConversionController.convertWAZIPLeads(
            new List<WAZIPLeadConversionController.Request>{ req }
        );
        System.assertEquals(1, results.size(), 'One result expected');
        System.assertEquals(false, results[0].success, 'Missing lead should fail');
        System.assertEquals('Lead is required for conversion.', results[0].message);
    }

    private static String getOpenLeadStatus() {
        List<LeadStatus> openStatuses = [
            SELECT MasterLabel
            FROM LeadStatus
            WHERE IsConverted = false
            ORDER BY SortOrder
            LIMIT 1
        ];
        System.assert(!openStatuses.isEmpty(), 'Org must have at least one non-converted LeadStatus');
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
        System.assert(!statuses.isEmpty(), 'Org must have at least one converted LeadStatus');
        return statuses[0].MasterLabel;
    }

    private static Group createWazipQueue() {
        if (cachedWazipQueue != null) {
            return cachedWazipQueue;
        }
        Group existingQueue = [
            SELECT Id, Name, DeveloperName, Type
            FROM Group
            WHERE Name = 'All WAZIP Form Leads'
            AND Type = 'Queue'
            LIMIT 1
        ];
        Group queue = existingQueue;
        if (queue == null) {
            String suffix = String.valueOf(DateTime.now().getTime());
            if (suffix.length() > 20) {
                suffix = suffix.substring(0, 20);
            }
            queue = new Group(
                Name = 'All WAZIP Form Leads',
                DeveloperName = 'All_WAZIP_Form_Leads_' + suffix,
                Type = 'Queue'
            );
            insert queue;
        }

        Set<String> requiredTypes = new Set<String>();
        if (isQueueTargetTypeAllowed('Account')) {
            requiredTypes.add('Account');
        }
        if (isQueueTargetTypeAllowed('Contact')) {
            requiredTypes.add('Contact');
        }
        Set<String> existingTypes = new Set<String>();
        if (!requiredTypes.isEmpty()) {
            for (QueueSobject qs : [
                SELECT SobjectType
                FROM QueueSobject
                WHERE QueueId = :queue.Id
                AND SobjectType IN :requiredTypes
            ]) {
                existingTypes.add(qs.SobjectType);
            }
            List<QueueSobject> queueTargets = new List<QueueSobject>();
            for (String sobjectType : requiredTypes) {
                if (!existingTypes.contains(sobjectType)) {
                    queueTargets.add(new QueueSobject(QueueId = queue.Id, SobjectType = sobjectType));
                }
            }
            if (!queueTargets.isEmpty()) {
                insert queueTargets;
            }
        }
        cachedWazipQueue = queue;
        return cachedWazipQueue;
    }

    private static Boolean isQueueTargetTypeAllowed(String sobjectType) {
        if (String.isBlank(sobjectType)) {
            return false;
        }
        Schema.DescribeFieldResult fieldInfo = QueueSobject.SObjectType.fields.SobjectType.getDescribe();
        for (Schema.PicklistEntry entry : fieldInfo.getPicklistValues()) {
            if (entry.getValue() == sobjectType) {
                return true;
            }
        }
        return false;
    }

    private static Boolean hasQueueTarget(Id queueId, String sobjectType) {
        if (queueId == null || String.isBlank(sobjectType)) {
            return false;
        }
        return [
            SELECT COUNT()
            FROM QueueSobject
            WHERE QueueId = :queueId
            AND SobjectType = :sobjectType
        ] > 0;
    }

    private static Account buildAccount(String name, String tin, String ubi) {
        return buildAccount(name, tin, ubi, null);
    }

    private static Account buildAccount(String name, String tin, String ubi, Id recordTypeId) {
        Account acct = new Account(
            Name = name,
            TIN__c = tin,
            Unique_Business_Identifier_UBI__c = ubi,
            BillingStreet = '1 Main',
            BillingCity = 'Anytown',
            BillingState = 'Washington',
            BillingStateCode = 'WA',
            BillingPostalCode = '12345',
            BillingCountry = 'United States',
            BillingCountryCode = 'US',
            ShippingStreet = '1 Main',
            ShippingCity = 'Anytown',
            ShippingState = 'Washington',
            ShippingStateCode = 'WA',
            ShippingPostalCode = '12345',
            ShippingCountry = 'United States',
            ShippingCountryCode = 'US'
        );
        if (recordTypeId != null) {
            acct.RecordTypeId = recordTypeId;
        }
        return acct;
    }

    private static Contact buildContact(Id accountId, String email) {
        return buildContact(accountId, email, null);
    }

    private static Contact buildContact(Id accountId, String email, Id recordTypeId) {
        Contact contact = new Contact(
            AccountId = accountId,
            FirstName = 'Test',
            LastName = 'Contact',
            Email = email,
            MailingStreet = '1 Main',
            MailingCity = 'Anytown',
            MailingState = 'Washington',
            MailingStateCode = 'WA',
            MailingPostalCode = '12345',
            MailingCountry = 'United States',
            MailingCountryCode = 'US'
        );
        if (recordTypeId != null) {
            contact.RecordTypeId = recordTypeId;
        }
        return contact;
    }

    private static Lead buildLead(String email, String tin, String ubi) {
        return buildLead(email, tin, ubi, null);
    }

    private static Lead buildLead(String email, String tin, String ubi, String leadEntityType) {
        Lead lead = new Lead(
            LastName = 'Lead',
            Company = 'TestCo',
            Email = email,
            TIN__c = tin,
            Unique_Business_Identifier_UBI__c = ubi,
            Street = '1 Main',
            City = 'Anytown',
            State = 'Washington',
            StateCode = 'WA',
            PostalCode = '12345',
            Country = 'United States',
            CountryCode = 'US',
            Status = getOpenLeadStatus()
        );
        if (leadEntityType != null) {
            lead.Lead_Entity_Type__c = leadEntityType;
        }
        return lead;
    }
}
