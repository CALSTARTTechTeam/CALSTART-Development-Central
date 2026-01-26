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
        List<ObjectNameResolver.RequestWrapper> requestList = new List<ObjectNameResolver.RequestWrapper>();
        ObjectNameResolver.RequestWrapper request = new ObjectNameResolver.RequestWrapper();
        Account tstAcct = new Account(Name = 'Test Account');
        Contact tstContact = new Contact(LastName = 'Test Contact', Account = tstAcct);
        insert tstAcct;
        insert tstContact;
        
        request.recordId = tstAcct.Id; // Replace with a valid record ID
        requestList.add(request);

        // Create an additional request for another record
        ObjectNameResolver.RequestWrapper additionalRequest = new ObjectNameResolver.RequestWrapper();
        additionalRequest.recordId = tstContact.Id;
        requestList.add(additionalRequest);

        ObjectNameResolver.RequestWrapper emptyRequest = new ObjectNameResolver.RequestWrapper();
        requestList.add(emptyRequest); // Add an empty request to test error handling
        
        // Call the compile method
        List<ObjectNameResolver.ResultWrapper> results = ObjectNameResolver.compile(requestList);

        // Verify the results
        System.assertEquals(3, results.size());
        ObjectNameResolver.ResultWrapper result = results[0];
        System.assertEquals('Account', result.outputValue);
        System.assertEquals('Contact', results[1].outputValue);
        System.assert(results[2].outputValue != null && results[2].outputValue.startsWith('Error:'));
    }
}
