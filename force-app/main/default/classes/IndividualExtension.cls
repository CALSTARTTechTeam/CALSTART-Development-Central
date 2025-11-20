public class IndividualExtension {
    public String recordId;
    public String email;

    public IndividualExtension(String recordId, String email) {
        this.recordId = recordId;
        this.email = email;
    }

    public String linkRecordWithIndividual(String recordId, String email) {
        List<List<SObject>> queryResults = [
            FIND :email IN EMAIL FIELDS RETURNING
                Lead  (Id, FirstName, LastName, Email, CreatedDate, IndividualId),
                Contact(Id, FirstName, LastName, Email, CreatedDate, IndividualId)
        ];

        List<SObject> pendingLink = new List<SObject>();
        SObject searchObject;

        for (SObject[] searchList : queryResults) {
            for (SObject candidate : searchList) {
                if (candidate.Id == recordId) {
                    continue; // avoid adding the triggering record twice
                }
                if (candidate.get('IndividualId') != null) {
                    if (searchObject == null) {
                        searchObject = candidate;
                    } else {
                        Datetime candidateCreated = (Datetime)candidate.get('CreatedDate');
                        Datetime currentCreated   = (Datetime)searchObject.get('CreatedDate');
                        if (candidateCreated < currentCreated) {
                            searchObject = candidate;
                        }
                    }
                } else {
                    pendingLink.add(candidate);
                }
            }
        }

        ObjectNameResult resolver = new ObjectNameResult(recordId);
        String triggeringObject = resolver.getObjName(recordId);
        Id individualId;

        if (searchObject == null) {
            String soql = 'SELECT FirstName, LastName, Email FROM ' + triggeringObject +
                          ' WHERE Id = \'' + String.escapeSingleQuotes(recordId) + '\'';
            SObject sourceRecord = Database.query(soql);

            Individual individual = new Individual();
            individual.FirstName  = (String)sourceRecord.get('FirstName');
            individual.LastName   = (String)sourceRecord.get('LastName');
            individual.Email__c   = (String)sourceRecord.get('Email');
            insert individual;

            individualId = individual.Id;
        } else {
            individualId = (Id)searchObject.get('IndividualId');
        }

        List<SObject> updateBatch = new List<SObject>();

        SObject triggeringRecord = Schema.getGlobalDescribe()
                                         .get(triggeringObject)
                                         .newSObject(recordId);
        triggeringRecord.put('IndividualId', individualId);
        updateBatch.add(triggeringRecord);

        for (SObject recordNeedingLink : pendingLink) {
            recordNeedingLink.put('IndividualId', individualId);
            updateBatch.add(recordNeedingLink);
        }

        update updateBatch;
        return String.valueOf(individualId);
    }
}
