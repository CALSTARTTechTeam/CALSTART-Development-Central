/**
 * @description       : Returns the object name for a given record Id or a list of record Ids.
 * @author            : Mike Brown
 * @group             : 
 * @last modified on  : 05-30-2025
 * @last modified by  : Mike Brown
**/
public class ObjectNameResolver {

    @InvocableMethod(label='Get Object Name from Record Id' description='Returns the object name for a given record Id')
    public static List<ResultWrapper> compile(List<RequestWrapper> inputList) {
        List<ResultWrapper> results = new List<ResultWrapper>();
        for (RequestWrapper input : inputList) {
            try {
                ObjectNameResult resolver = new ObjectNameResult(input.recordId);
                results.add(new ResultWrapper(resolver.getObjName(resolver.rcdId)));
            } catch (Exception e) {
                results.add(new ResultWrapper('Error: ' + e.getMessage()));
            }
        }
        System.debug('results: ' + results);
        return results;
    }


                /*
                // Get the object name(s) from list of record Ids
                result.objectNames = new List<String>();
                if (request.recordId != null) {
                    // If a single record Id is provided, add it to the list
                    result.objectNames.addAll(getObjectNamesFromIds(new List<String>{request.recordId}));
                } else if (request.recordIds != null && !request.recordIds.isEmpty()) {
                    // If multiple record Ids are provided, get their object names
                    result.objectNames.addAll(getObjectNamesFromIds(request.recordIds));
                }
                // If no record Ids are provided, initialize the list
                if (request.recordIds == null) {
                    request.recordIds = new List<String>();
                }
                // If no record Ids are provided, set an error message
                if (request.recordIds.isEmpty() && request.recordId == null) {
                    result.errorMessage = 'No record IDs provided.';
                }
                if (result.objectNames.isEmpty()) {
                    result.errorMessage = 'No valid object names found.';
                }
                if (result.objectNames.size() != request.recordIds.size()) {
                    result.errorMessage = 'Some record IDs did not resolve to valid object names.';
                }
            } catch (Exception e) {
                result.errorMessage = e.getMessage();
            }
            System.debug('Result: ' + result);
            // Add the result to the results wrapper
            resultsWrapper.add(result);
        }
        System.debug('Results Wrapper: ' + resultsWrapper);
        return resultsWrapper;
    }

    public static List<String> getObjectNamesFromIds(List<String> recordIds) {
        List<String> objectNames = new List<String>();
        for (String recordId : recordIds) {
            Schema.SObjectType sObjectType = ((Id)recordId).getSObjectType();

            // Retrieve the object name from the SObjectType
            String objectName = sObjectType.getDescribe().getName();

            // Add the object name to the list
            objectNames.add(objectName);
        }
        return objectNames;
    }*/

    public class RequestWrapper {
        @InvocableVariable
        public String recordId;

        //@InvocableVariable
        //public List<String> recordIds;
    }

    public class ResultWrapper {
        @InvocableVariable(label='output') public String outputValue;

        public ResultWrapper() {}

        public ResultWrapper(String outputValue) {
            this.outputValue = outputValue;
        }
    }

    /*public class Result {
        @InvocableVariable
        public String objectName;

        @InvocableVariable
        public String errorMessage;

        @InvocableVariable
        public List<String> objectNames;

        @InvocableVariable
        public List<String> errorMessages;
    }*/
}
