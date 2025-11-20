public class IndividualHandler {

    @InvocableMethod(label='Link record with Individual record' description='Links a record with an Individual record')
    public static List<ResultWrapper> linkRecordWithIndividual(List<RequestWrapper> inputList) {
        List<ResultWrapper> results = new List<ResultWrapper>();
        for (RequestWrapper input : inputList) {
            //Map<String, List<String>> resourceMap = new Map<String, List<String>>();
            try {
                //for (String recordId : input.recordIds) {
                    // Get the object name from the record Id
                    //ObjectNameResult resolver = new ObjectNameResult(input.recordId);

                    
                    //if (input.individualId == null) {
                        IndividualExtension iExt = new IndividualExtension(input.recordId, input.email);
                        results.add(new ResultWrapper(iExt.linkRecordWithIndividual(iExt.recordId, iExt.email)));
                    //}
                    

                    //String outputResults = getIndividualId(input);
                    //results.add(new ResultWrapper(outputResults));
                //}
                //String outputResults = getIndividualId(input);

                /*if (outputResults.contains('Error: ')) {
                    results.add(new ResultWrapper(outputResults));
                } else {'))

                    String resolver = resolver.getObjName(input.recordId);

                    if (resourceMap.containsKey(resolver)) {
                        resourseMap.get(resolver).add(recordId);
                    } else {
                        resourceMap.put(resolver, new List<String>{recordId});
                    }
                }*/               
            } catch (Exception e) {
                results.add(new ResultWrapper('Error: ' + e.getMessage() + ' | ' + e.getStackTraceString()));
                //results.add(new ResultWrapper('Error: ' + e.getMessage()));
                //results.add(new ResultWrapper('Error:);
            }
        }
        return results;
    }

    /*public String getIndividualId(RequestWrapper input) {        
    //public IndividualLink getIndividual(RequestWrapper input) {
        //IndividualLink result = new IndividualLink();

        List<List<SObject>> queryResults = [FIND :input.email IN EMAIL FIELDS 
                                            RETURNING Lead(Id, FirstName, LastName, Email, IndividualId Where IndividualId != null), Contact, User];
                                                      /*Contact(Id, FirstName, LastName, Email, IndividualId Where IndividualId != null), 
                                                      User(Id, FirstName, LastName, Email, IndividualId Where IndividualId != null)];*/
        
        /*if (queryResults.size() > 0) {
            //result.individualId = queryResults[0].get('IndividualId');
            return queryResults[0].get('IndividualId').toString();
        } else {
            Individual individual = new Individual();
            String resource = resolver.getObjName(input.recordId);
            switch on resource {
                when 'Lead' {
                    Lead lead = [SELECT Id, FirstName, LastName, Email, IndividualId FROM Lead WHERE Id =: input.recordId];
                    individual.FirstName = lead.FirstName;
                    individual.LastName = lead.LastName;
                    individual.Email = lead.Email;
                    insert individual;

                    lead.IndividualId = individual.Id;
                    update lead;

                }
                when 'Contact' {
                    Contact contact = [SELECT Id, FirstName, LastName, Email FROM Contact WHERE Id =: input.recordId];
                    individual.FirstName = contact.FirstName;
                    individual.LastName = contact.LastName;
                    individual.Email = contact.Email;
                    insert individual;

                    contact.IndividualId = individual.Id;
                    update contact;
                }
                when 'User' {
                    User user = [SELECT Id, FirstName, LastName, Email, IndividualId FROM User WHERE Id =: input.recordId];
                    individual.FirstName = user.FirstName;
                    individual.LastName = user.LastName;
                    individual.Email = user.Email;
                    insert individual;

                    user.IndividualId = individual.Id;
                    update user;
                }
            }

            if (individual.Id != null) {
                //result.individualId = individual.Id;
                return individual.Id.toString();
            } else {
                return 'Error: Individual not created or found';
            }            
        }
    }*/


    /*public List<Individual> getIndividuals(Map<String, List<String>> resourceMap) {
        List<Individual> individuals = new List<Individual>();
        for (String resource : resourceMap.keySet()) {
            List<String> recordIds = resourceMap.get(resource);
            switch on resource {
                when 'Lead' {
                    for (String recordId : recordIds) {
                        Lead lead = [SELECT Id, FirstName, LastName, Email FROM Lead WHERE Id = :recordId];
                }
            }
        }
    }*/

    public class RequestWrapper {
        @InvocableVariable
        public String recordId;

        @InvocableVariable
        public String email;

        //@InvocableVariable
        //public String individualId;
    }

    /*public class IndividualLink{
        public String IndividualId;
    }*/

    public class ResultWrapper {
        @InvocableVariable
        public String outputValue;

        public ResultWrapper() {}

        public ResultWrapper(String outputValue) {
            this.outputValue = outputValue;
        }
    }

        
}