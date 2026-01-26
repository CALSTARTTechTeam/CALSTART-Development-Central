/**
 * @description       : Returns the object name for a given record Id.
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

    public class RequestWrapper {
        @InvocableVariable public String recordId;
    }

    public class ResultWrapper {
        @InvocableVariable(label='output') public String outputValue;

        public ResultWrapper() {}

        public ResultWrapper(String outputValue) {
            this.outputValue = outputValue;
        }
    }
}