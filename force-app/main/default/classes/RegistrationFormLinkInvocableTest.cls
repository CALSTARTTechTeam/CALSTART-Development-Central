@IsTest
private class RegistrationFormLinkInvocableTest {
    private static RegistrationFormLinkInvocable.Request makeRequest(String recordId) {
        RegistrationFormLinkInvocable.Request request = new RegistrationFormLinkInvocable.Request();
        request.recordId = recordId;
        return request;
    }

    private static VisualAntidote__Previous_Form__c createActiveForm(String name) {
        VisualAntidote__Previous_Form__c formRecord = new VisualAntidote__Previous_Form__c(
            Name = name,
            VisualAntidote__Active__c = true
        );
        insert formRecord;
        return formRecord;
    }

    @IsTest
    static void testNullOrEmptyRequests() {
        List<RegistrationFormLinkInvocable.Response> emptyResponse =
            RegistrationFormLinkInvocable.getRegistrationFormLinks(null);
        System.assertEquals(0, emptyResponse.size(), 'Expected no responses for null input.');

        emptyResponse = RegistrationFormLinkInvocable.getRegistrationFormLinks(
            new List<RegistrationFormLinkInvocable.Request>()
        );
        System.assertEquals(0, emptyResponse.size(), 'Expected no responses for empty input.');
    }

    @IsTest
    static void testInvalidAndUnsupportedRequests() {
        Account account = new Account(Name = 'Test Account');
        insert account;

        List<RegistrationFormLinkInvocable.Request> requests = new List<RegistrationFormLinkInvocable.Request>{
            null,
            makeRequest(''),
            makeRequest('123'),
            makeRequest(account.Id)
        };

        List<RegistrationFormLinkInvocable.Response> responses =
            RegistrationFormLinkInvocable.getRegistrationFormLinks(requests);

        System.assertEquals(4, responses.size(), 'Response count should match input count.');
        System.assertEquals('Missing record Id input.', responses[0].errorMessage);
        System.assertEquals('Missing record Id input.', responses[1].errorMessage);
        System.assertEquals('Invalid record Id: 123', responses[2].errorMessage);
        System.assertEquals('Account', responses[3].objectName);
        System.assertEquals('Unsupported sObject type: Account', responses[3].errorMessage);
    }

    @IsTest
    static void testLeadNotFound() {
        Lead lead = new Lead(LastName = 'Missing', Company = 'Test Co');
        insert lead;
        Id leadId = lead.Id;
        delete lead;

        List<RegistrationFormLinkInvocable.Response> responses =
            RegistrationFormLinkInvocable.getRegistrationFormLinks(
                new List<RegistrationFormLinkInvocable.Request>{ makeRequest(leadId) }
            );

        System.assertEquals(1, responses.size());
        System.assertEquals('Lead', responses[0].objectName);
        System.assert(responses[0].errorMessage != null && responses[0].errorMessage.contains('Lead not found'));
    }

    @IsTest
    static void testMissingEntityType() {
        Lead lead = new Lead(LastName = 'NoType', Company = 'Test Co');
        insert lead;

        List<RegistrationFormLinkInvocable.Response> responses =
            RegistrationFormLinkInvocable.getRegistrationFormLinks(
                new List<RegistrationFormLinkInvocable.Request>{ makeRequest(lead.Id) }
            );

        System.assertEquals(1, responses.size());
        System.assertEquals('Lead', responses[0].objectName);
        System.assertEquals('Unsupported or missing Lead_Entity_Type__c.', responses[0].errorMessage);
    }

    @IsTest
    static void testMissingFormRecord() {
        Lead lead = new Lead(
            LastName = 'Dealer',
            Company = 'Test Co',
            Lead_Entity_Type__c = 'Dealer'
        );
        insert lead;

        List<RegistrationFormLinkInvocable.Response> responses =
            RegistrationFormLinkInvocable.getRegistrationFormLinks(
                new List<RegistrationFormLinkInvocable.Request>{ makeRequest(lead.Id) }
            );

        System.assertEquals(1, responses.size());
        System.assertEquals('Lead', responses[0].objectName);
        System.assert(
            responses[0].errorMessage != null &&
            responses[0].errorMessage.startsWith('Missing or inactive form:')
        );
    }

    @IsTest
    static void testLeadAccessFailure() {
        Lead lead = new Lead(LastName = 'NoAccess', Company = 'Test Co', Lead_Entity_Type__c = 'Dealer');
        insert lead;

        RegistrationFormLinkInvocable.accessFailureMode = 'Lead';
        List<RegistrationFormLinkInvocable.Response> responses =
            RegistrationFormLinkInvocable.getRegistrationFormLinks(
                new List<RegistrationFormLinkInvocable.Request>{ makeRequest(lead.Id) }
            );

        System.assertEquals(1, responses.size());
        System.assertEquals('Lead', responses[0].objectName);
        System.assertEquals('Insufficient access to Lead.', responses[0].errorMessage);
    }

    @IsTest
    static void testLeadFieldAccessFailure() {
        Lead lead = new Lead(LastName = 'NoLeadFields', Company = 'Test Co', Lead_Entity_Type__c = 'Dealer');
        insert lead;

        RegistrationFormLinkInvocable.accessFailureMode = 'LeadFields';
        List<RegistrationFormLinkInvocable.Response> responses =
            RegistrationFormLinkInvocable.getRegistrationFormLinks(
                new List<RegistrationFormLinkInvocable.Request>{ makeRequest(lead.Id) }
            );

        System.assertEquals(1, responses.size());
        System.assertEquals('Lead', responses[0].objectName);
        System.assertEquals('Insufficient access to Lead fields.', responses[0].errorMessage);
    }

    @IsTest
    static void testFormAccessFailure() {
        Lead lead = new Lead(LastName = 'NoFormAccess', Company = 'Test Co', Lead_Entity_Type__c = 'Dealer');
        insert lead;

        RegistrationFormLinkInvocable.accessFailureMode = 'Form';
        List<RegistrationFormLinkInvocable.Response> responses =
            RegistrationFormLinkInvocable.getRegistrationFormLinks(
                new List<RegistrationFormLinkInvocable.Request>{ makeRequest(lead.Id) }
            );

        System.assertEquals(1, responses.size());
        System.assertEquals('Lead', responses[0].objectName);
        System.assertEquals('Insufficient access to form records.', responses[0].errorMessage);
    }

    @IsTest
    static void testFormFieldAccessFailure() {
        Lead lead = new Lead(LastName = 'NoFormFields', Company = 'Test Co', Lead_Entity_Type__c = 'Dealer');
        insert lead;

        RegistrationFormLinkInvocable.accessFailureMode = 'FormFields';
        List<RegistrationFormLinkInvocable.Response> responses =
            RegistrationFormLinkInvocable.getRegistrationFormLinks(
                new List<RegistrationFormLinkInvocable.Request>{ makeRequest(lead.Id) }
            );

        System.assertEquals(1, responses.size());
        System.assertEquals('Lead', responses[0].objectName);
        System.assertEquals('Insufficient access to form fields.', responses[0].errorMessage);
    }

    @IsTest
    static void testLeadUpdateAccessFailure() {
        Lead lead = new Lead(LastName = 'NoUpdate', Company = 'Test Co', Lead_Entity_Type__c = 'Dealer');
        insert lead;
        createActiveForm('WAZIP Dealer Registration Form v2');

        RegistrationFormLinkInvocable.accessFailureMode = 'LeadUpdate';
        List<RegistrationFormLinkInvocable.Response> responses =
            RegistrationFormLinkInvocable.getRegistrationFormLinks(
                new List<RegistrationFormLinkInvocable.Request>{ makeRequest(lead.Id) }
            );

        System.assertEquals(1, responses.size());
        System.assertEquals('Lead', responses[0].objectName);
        System.assertEquals('Insufficient access to update Lead fields.', responses[0].errorMessage);
    }

    @IsTest
    static void testFastFormsFailureHandled() {
        Lead lead = new Lead(LastName = 'FastForms', Company = 'Test Co', Lead_Entity_Type__c = 'Dealer');
        insert lead;
        createActiveForm('WAZIP Dealer Registration Form v2');

        RegistrationFormLinkInvocable.forceFastFormsFailure = true;
        List<RegistrationFormLinkInvocable.Response> responses =
            RegistrationFormLinkInvocable.getRegistrationFormLinks(
                new List<RegistrationFormLinkInvocable.Request>{ makeRequest(lead.Id) }
            );

        System.assertEquals(1, responses.size());
        System.assertEquals('Lead', responses[0].objectName);
        System.assertEquals('Failed to generate form link.', responses[0].errorMessage);
    }
}
