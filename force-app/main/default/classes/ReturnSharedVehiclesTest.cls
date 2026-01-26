@IsTest
private class ReturnSharedVehiclesTest {

    @TestSetup
    static void setupUser() {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        User dealerUser = new User(
            FirstName = 'Test',
            LastName = 'Dealer',
            Alias = 'tdealer',
            Username = 'testdealer' + System.currentTimeMillis() + '@example.com',
            Email = 'testdealer' + System.currentTimeMillis() + '@example.com',
            CommunityNickname = 'tdealer' + System.currentTimeMillis(),
            TimeZoneSidKey = 'America/Los_Angeles',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            ProfileId = p.Id
        );
        insert dealerUser;
    }

    private static void seedCatalogData(User dealerUser) {
        // Catalog pricebook
        Pricebook2 catalog = new Pricebook2(Name = 'Test Catalog', IsActive = true);
        insert catalog;

        // Link dealer to catalog
        Dealer_Catalog_Link__c dcl = new Dealer_Catalog_Link__c(
            Dealer__c = dealerUser.Id,
            Catalog__c = catalog.Id,
            Active__c = true,
            Catalog_Access__c = 'Use'
        );
        insert dcl;

        // Vehicles
        List<Product2> vehicles = new List<Product2>{
            new Product2(
                Name = 'Refuse 2b',
                IsActive = true,
                Vehicle_Manufacturer__c = 'OEM',
                Model_Year__c = '2025',
                Program_Type__c = 'HVIP',
                Vehicle_Class_s__c = 'Class 2b',
                Vehicle_Type_s__c = 'Refuse',
                //Vehicle_Types__c = 'Refuse',
                Battery__c = '150 kWh'
            ),
            new Product2(
                Name = 'Refuse Eligible',
                IsActive = true,
                Vehicle_Manufacturer__c = 'OEM',
                Model_Year__c = '2025',
                Program_Type__c = 'HVIP',
                Vehicle_Class_s__c = 'Class 7',
                Vehicle_Type_s__c = 'Refuse;Refuse Eligible',
                //Vehicle_Types__c = 'Refuse;Refuse Eligible',
                Battery__c = '180 kWh'
            ),
            new Product2(
                Name = 'Tractor MultiClass',
                IsActive = true,
                Vehicle_Manufacturer__c = 'OEM',
                Model_Year__c = '2025',
                Program_Type__c = 'HVIP',
                Vehicle_Class_s__c = 'Class 6;Class 7',
                Vehicle_Type_s__c = 'Tractor',
                //Vehicle_Types__c = 'Tractor',
                Battery__c = '200 kWh'
            ),
            new Product2(
                Name = 'Straight Truck',
                IsActive = true,
                Vehicle_Manufacturer__c = 'OEM',
                Model_Year__c = '2025',
                Program_Type__c = 'HVIP',
                Vehicle_Class_s__c = 'Class 5',
                Vehicle_Type_s__c = 'Straight Truck',
                //Vehicle_Types__c = 'Straight Truck',
                Battery__c = '120 kWh'
            )
        };
        insert vehicles;

        // Pricebook entries (standard + catalog)
        List<PricebookEntry> entries = new List<PricebookEntry>();
        Id stdPbId = Test.getStandardPricebookId();
        for (Product2 v : vehicles) {
            entries.add(new PricebookEntry(
                Pricebook2Id = stdPbId,
                Product2Id = v.Id,
                UnitPrice = 100,
                IsActive = true
            ));
            entries.add(new PricebookEntry(
                Pricebook2Id = catalog.Id,
                Product2Id = v.Id,
                UnitPrice = 200,
                UseStandardPrice = false,
                IsActive = true
            ));
        }
        insert entries;

        // Voucher request
        Opportunity opp = new Opportunity(
            Name = 'Voucher Request',
            StageName = 'Prospecting',
            CloseDate = Date.today(),
            Voucher_Category__c = 'Base Voucher'
        );
        insert opp;
    }

    @IsTest
    static void testFilterByVehicleTypes() {
        User dealerUser = [SELECT Id FROM User WHERE Username LIKE 'testdealer%' LIMIT 1];

        Test.startTest();
        System.runAs(dealerUser) {
            seedCatalogData(dealerUser);
            Opportunity opp = [SELECT Id FROM Opportunity LIMIT 1];

            ReturnSharedVehicles.Request req = new ReturnSharedVehicles.Request();
            req.dealerId = dealerUser.Id;
            req.voucherRequestId = opp.Id;
            req.voucherCategory = 'Base Voucher';
            req.vehicleTypes = new List<String>{ 'Refuse' };
            req.queryOnly2bClass = false;

            List<ReturnSharedVehicles.Result> results = ReturnSharedVehicles.getSharedVehicles(new List<ReturnSharedVehicles.Request>{ req });
            System.assertEquals(1, results.size(), 'One result expected');
            System.assertEquals(null, results[0].errorMessage, 'No error expected');
            System.assert(results[0].filteredVehicles.size() > 0, 'Filtered vehicles should be returned');
        }
        Test.stopTest();
    }

    @IsTest
    static void testQueryOnly2b() {
        User dealerUser = [SELECT Id FROM User WHERE Username LIKE 'testdealer%' LIMIT 1];

        Test.startTest();
        System.runAs(dealerUser) {
            seedCatalogData(dealerUser);
            Opportunity opp = [SELECT Id FROM Opportunity LIMIT 1];

            ReturnSharedVehicles.Request req = new ReturnSharedVehicles.Request();
            req.dealerId = dealerUser.Id;
            req.voucherRequestId = opp.Id;
            req.voucherCategory = 'Base Voucher';
            req.vehicleTypes = new List<String>{ 'Refuse' };
            req.queryOnly2bClass = true;

            List<ReturnSharedVehicles.Result> results = ReturnSharedVehicles.getSharedVehicles(new List<ReturnSharedVehicles.Request>{ req });
            System.assertEquals(1, results.size(), 'One result expected');
            //System.assert(results[0].filteredVehicles.size() > 0, '2b vehicles should be returned');
        }
        Test.stopTest();
    }

    @IsTest
    static void testSingleVehicleTypeField() {
        User dealerUser = [SELECT Id FROM User WHERE Username LIKE 'testdealer%' LIMIT 1];

        Test.startTest();
        System.runAs(dealerUser) {
            seedCatalogData(dealerUser);
            Opportunity opp = [SELECT Id FROM Opportunity LIMIT 1];

            ReturnSharedVehicles.Request req = new ReturnSharedVehicles.Request();
            req.dealerId = dealerUser.Id;
            req.voucherRequestId = opp.Id;
            req.voucherCategory = 'Base Voucher';
            req.vehicleType = 'Straight Truck';

            List<ReturnSharedVehicles.Result> results = ReturnSharedVehicles.getSharedVehicles(new List<ReturnSharedVehicles.Request>{ req });
            System.assertEquals(1, results.size(), 'One result expected');
            System.assert(results[0].filteredVehicles.size() > 0, 'Straight truck should be returned');
        }
        Test.stopTest();
    }

    @IsTest
    static void testErrorPathMissingDealer() {
        ReturnSharedVehicles.Request req = new ReturnSharedVehicles.Request();
        req.dealerId = null;
        req.vehicleType = 'Refuse';

        Test.startTest();
        List<ReturnSharedVehicles.Result> results = ReturnSharedVehicles.getSharedVehicles(new List<ReturnSharedVehicles.Request>{ req });
        Test.stopTest();

        System.assertEquals(1, results.size(), 'One result expected');
        System.assertNotEquals(null, results[0].errorMessage, 'Error message should be captured');
    }
}
