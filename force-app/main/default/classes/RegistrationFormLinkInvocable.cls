public with sharing class RegistrationFormLinkInvocable {
    @TestVisible private static String accessFailureMode;
    @TestVisible private static Boolean forceFastFormsFailure = false;
    public class Request {
        @InvocableVariable(required=true)
        public String recordId;
    }

    public class Response {
        @InvocableVariable
        public String formUrl;

        @InvocableVariable
        public String objectName;

        @InvocableVariable
        public String errorMessage;
    }

    @InvocableMethod(
        label='Get Registration Form Link'
        description='Returns the registration form URL for a Lead based on Lead_Entity_Type__c.'
    )
    public static List<Response> getRegistrationFormLinks(List<Request> requests) {
        List<Response> responses = new List<Response>();
        if (requests == null || requests.isEmpty()) {
            return responses;
        }

        Map<Id, List<Integer>> leadIndexById = new Map<Id, List<Integer>>();
        List<ObjectNameResolver.RequestWrapper> resolverInputs = new List<ObjectNameResolver.RequestWrapper>();
        List<Integer> resolverIndexes = new List<Integer>();
        List<Id> resolverIds = new List<Id>();
        for (Integer i = 0; i < requests.size(); i++) {
            Response response = new Response();
            responses.add(response);

            Request request = requests[i];
            if (request == null || String.isBlank(request.recordId)) {
                response.errorMessage = 'Missing record Id input.';
                continue;
            }

            try {
                Id recordId = (Id)request.recordId;
                ObjectNameResolver.RequestWrapper resolverInput = new ObjectNameResolver.RequestWrapper();
                resolverInput.recordId = request.recordId;
                resolverInputs.add(resolverInput);
                resolverIndexes.add(i);
                resolverIds.add(recordId);
            } catch (Exception e) {
                response.errorMessage = 'Invalid record Id: ' + request.recordId;
                continue;
            }
        }

        // Resolve object types using ObjectNameResolver before querying records.
        if (!resolverInputs.isEmpty()) {
            List<ObjectNameResolver.ResultWrapper> resolvedNames = ObjectNameResolver.compile(resolverInputs);
            if (resolvedNames.size() != resolverInputs.size()) {
                for (Integer responseIndex : resolverIndexes) {
                    responses[responseIndex].errorMessage = 'Failed to resolve object type.';
                }
                return responses;
            }
            for (Integer i = 0; i < resolvedNames.size(); i++) {
                Integer responseIndex = resolverIndexes[i];
                Id recordId = resolverIds[i];
                String objectName = resolvedNames[i] == null ? null : resolvedNames[i].outputValue;
                if (String.isBlank(objectName) || objectName.startsWith('Error:')) {
                    responses[responseIndex].errorMessage = 'Failed to resolve object type.';
                    continue;
                }
                responses[responseIndex].objectName = objectName;
                if (objectName != 'Lead') {
                    responses[responseIndex].errorMessage = 'Unsupported sObject type: ' + objectName;
                    continue;
                }

                // Track which response indices map to each Lead Id to preserve order.
                if (!leadIndexById.containsKey(recordId)) {
                    leadIndexById.put(recordId, new List<Integer>());
                }
                leadIndexById.get(recordId).add(responseIndex);
            }
        }

        if (leadIndexById.isEmpty()) {
            return responses;
        }

        // Load entity type and existing link fields for each Lead.
        if ((Test.isRunningTest() && accessFailureMode == 'Lead') ||
            !Schema.sObjectType.Lead.isAccessible()
        ) {
            for (Id leadId : leadIndexById.keySet()) {
                for (Integer index : leadIndexById.get(leadId)) {
                    responses[index].errorMessage = 'Insufficient access to Lead.';
                }
            }
            return responses;
        }

        Map<String, Schema.SObjectField> leadFieldMap = Schema.SObjectType.Lead.fields.getMap();
        List<String> requiredLeadFields = new List<String>{
            'Lead_Entity_Type__c',
            'Lead_Dealer_Registration_Form_Link__c',
            'Lead_Purchaser_Registration_Form_Link__c',
            'Lead_OEM_Registration_Link__c'
        };
        for (String fieldName : requiredLeadFields) {
            Schema.SObjectField fieldToken = leadFieldMap.get(fieldName);
            if ((Test.isRunningTest() && accessFailureMode == 'LeadFields') ||
                fieldToken == null ||
                !fieldToken.getDescribe().isAccessible()
            ) {
                for (Id leadId : leadIndexById.keySet()) {
                    for (Integer index : leadIndexById.get(leadId)) {
                        responses[index].errorMessage = 'Insufficient access to Lead fields.';
                    }
                }
                return responses;
            }
        }

        Map<Id, Lead> leadById = new Map<Id, Lead>([
            SELECT Id,
                Lead_Entity_Type__c,
                Lead_Dealer_Registration_Form_Link__c,
                Lead_Purchaser_Registration_Form_Link__c,
                Lead_OEM_Registration_Link__c
            FROM Lead
            WHERE Id IN :leadIndexById.keySet()
        ]);

        // Map Lead entity type to the active form name and the Lead link field.
        Map<String, String> formNameByType = new Map<String, String>{
            'Dealer' => 'WAZIP Dealer Registration Form v2',
            'OEM' => 'WAZIP OEM Interest Form',
            'Purchaser' => 'WAZIP Purchaser Interest Form (Long)'
        };
        Map<String, String> linkFieldByType = new Map<String, String>{
            'Dealer' => 'Lead_Dealer_Registration_Form_Link__c',
            'OEM' => 'Lead_OEM_Registration_Link__c',
            'Purchaser' => 'Lead_Purchaser_Registration_Form_Link__c'
        };

        Map<String, List<Id>> leadIdsByType = new Map<String, List<Id>>();
        Map<Id, String> entityTypeByLeadId = new Map<Id, String>();
        for (Id leadId : leadIndexById.keySet()) {
            Lead leadRecord = leadById.get(leadId);
            if (leadRecord == null) {
                for (Integer index : leadIndexById.get(leadId)) {
                    responses[index].errorMessage = 'Lead not found: ' + leadId;
                }
                continue;
            }

            String entityType = leadRecord.Lead_Entity_Type__c;
            entityTypeByLeadId.put(leadId, entityType);
            if (String.isBlank(entityType) || !formNameByType.containsKey(entityType)) {
                for (Integer index : leadIndexById.get(leadId)) {
                    responses[index].errorMessage = 'Unsupported or missing Lead_Entity_Type__c.';
                }
                continue;
            }

            if (!leadIdsByType.containsKey(entityType)) {
                leadIdsByType.put(entityType, new List<Id>());
            }
            leadIdsByType.get(entityType).add(leadId);
        }

        if (leadIdsByType.isEmpty()) {
            return responses;
        }

        // Query the active form records for the entity types present in this batch.
        Set<String> requiredFormNames = new Set<String>();
        for (String entityType : leadIdsByType.keySet()) {
            requiredFormNames.add(formNameByType.get(entityType));
        }

        Map<String, Id> formIdByName = new Map<String, Id>();
        if ((Test.isRunningTest() && accessFailureMode == 'Form') ||
            !Schema.sObjectType.VisualAntidote__Previous_Form__c.isAccessible()
        ) {
            for (Id leadId : leadIndexById.keySet()) {
                for (Integer index : leadIndexById.get(leadId)) {
                    responses[index].errorMessage = 'Insufficient access to form records.';
                }
            }
            return responses;
        }
        Map<String, Schema.SObjectField> formFieldMap =
            Schema.SObjectType.VisualAntidote__Previous_Form__c.fields.getMap();
        if ((Test.isRunningTest() && accessFailureMode == 'FormFields') ||
            formFieldMap.get('Name') == null ||
            !formFieldMap.get('Name').getDescribe().isAccessible() ||
            formFieldMap.get('VisualAntidote__Active__c') == null ||
            !formFieldMap.get('VisualAntidote__Active__c').getDescribe().isAccessible()
        ) {
            for (Id leadId : leadIndexById.keySet()) {
                for (Integer index : leadIndexById.get(leadId)) {
                    responses[index].errorMessage = 'Insufficient access to form fields.';
                }
            }
            return responses;
        }
        for (VisualAntidote__Previous_Form__c formRecord : [
            SELECT Id, Name
            FROM VisualAntidote__Previous_Form__c
            WHERE VisualAntidote__Active__c = true
            AND Name IN :requiredFormNames
        ]) {
            formIdByName.put(formRecord.Name, formRecord.Id);
        }

        // Skip updates and return an error when the required form is missing or inactive.
        for (String entityType : new List<String>(leadIdsByType.keySet())) {
            String formName = formNameByType.get(entityType);
            if (!formIdByName.containsKey(formName)) {
                for (Id leadId : leadIdsByType.get(entityType)) {
                    for (Integer index : leadIndexById.get(leadId)) {
                        responses[index].errorMessage = 'Missing or inactive form: ' + formName;
                    }
                }
                leadIdsByType.remove(entityType);
            }
        }

        // Update Lead link fields via FastForms to generate the URL for each entity type.
        for (String entityType : new List<String>(leadIdsByType.keySet())) {
            String linkField = linkFieldByType.get(entityType);
            Schema.SObjectField linkFieldToken = leadFieldMap.get(linkField);
            if ((Test.isRunningTest() && accessFailureMode == 'LeadUpdate') ||
                linkFieldToken == null ||
                !linkFieldToken.getDescribe().isUpdateable()
            ) {
                for (Id leadId : leadIdsByType.get(entityType)) {
                    for (Integer index : leadIndexById.get(leadId)) {
                        responses[index].errorMessage = 'Insufficient access to update Lead fields.';
                    }
                }
                leadIdsByType.remove(entityType);
            }
        }

        for (String entityType : leadIdsByType.keySet()) {
            String formName = formNameByType.get(entityType);
            try {
                if (Test.isRunningTest() && forceFastFormsFailure) {
                    throw new CalloutException('Forced FastForms failure.');
                }
                VisualAntidote.FastFormsUtilities.DoUpdateRecords(
                    'Lead',
                    linkFieldByType.get(entityType),
                    formIdByName.get(formName),
                    leadIdsByType.get(entityType),
                    null
                );
            } catch (Exception e) {
                for (Id leadId : leadIdsByType.get(entityType)) {
                    for (Integer index : leadIndexById.get(leadId)) {
                        responses[index].errorMessage = 'Failed to generate form link.';
                    }
                }
            }
        }

        // Re-query the updated Leads to return the generated URL.
        Map<Id, Lead> updatedLeadById = new Map<Id, Lead>([
            SELECT Id,
                Lead_Dealer_Registration_Form_Link__c,
                Lead_Purchaser_Registration_Form_Link__c,
                Lead_OEM_Registration_Link__c
            FROM Lead
            WHERE Id IN :leadIndexById.keySet()
        ]);

        for (Id leadId : leadIndexById.keySet()) {
            String entityType = entityTypeByLeadId.get(leadId);
            if (String.isBlank(entityType) || !linkFieldByType.containsKey(entityType)) {
                continue;
            }

            Lead updatedLead = updatedLeadById.get(leadId);
            if (updatedLead == null) {
                continue;
            }

            String linkField = linkFieldByType.get(entityType);
            String formUrl = (String)updatedLead.get(linkField);
            for (Integer index : leadIndexById.get(leadId)) {
                if (responses[index].errorMessage == null) {
                    responses[index].formUrl = formUrl;
                }
            }
        }

        return responses;
    }
}
