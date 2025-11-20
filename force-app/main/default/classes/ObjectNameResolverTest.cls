/**
 * @description       : 
 * @author            : Mike Brown
 * @group             : 
 * @last modified on  : 06-18-2025
 * @last modified by  : Mike Brown
**/
@isTest
private class ObjectNameResolverTest {

@IsTest
    static void testCompile() {
        // Create test data
        List<ObjectNameResolver.Request> requestList = new List<ObjectNameResolver.Request>();
        ObjectNameResolver.Request request = new ObjectNameResolver.Request();
        List<String> recordIds = new List<String>();
        Account tstAcct = new Account(Name = 'Test Account');
        Contact tstContact = new Contact(LastName = 'Test Contact', Account = tstAcct);
        insert tstAcct;
        insert tstContact;
        
        request.recordId = tstAcct.Id.toString(); // Replace with a valid record ID
        requestList.add(request);

        // Create an additional request with the multiple record IDs
        recordIds.add(tstAcct.Id);
        recordIds.add(tstContact.Id);
        ObjectNameResolver.Request additionalRequest = new ObjectNameResolver.Request();
        additionalRequest.recordIds = recordIds; // Use the same record IDs for additional requests
        requestList.add(additionalRequest);

        ObjectNameResolver.Request emptyRequest = new ObjectNameResolver.Request();
        requestList.add(emptyRequest); // Add an empty request to test error handling
        
        // Call the compile method
        List<ObjectNameResolver.Result> results = ObjectNameResolver.compile(requestList);

        // Verify the results
        System.assertEquals(3, results.size());
        ObjectNameResolver.Result result = results[0];
        System.assertNotEquals(null, result.objectNames);
        System.assertEquals(1, result.objectNames.size());
        System.assertEquals('Account', result.objectNames[0]);
    }

@IsTest
    static void testGetObjectNamesFromIds() {
        // Create test data
        List<String> recordIds = new List<String>();
        Account tstAcct = new Account(Name = 'Test Account');
        insert tstAcct;
        recordIds.add(tstAcct.Id);

        // Call the method being tested
        List<String> objectNames = ObjectNameResolver.getObjectNamesFromIds(recordIds);

        // Verify the results
        System.assertEquals(1, objectNames.size());
        System.assertEquals('Account', objectNames[0]);
    }
}