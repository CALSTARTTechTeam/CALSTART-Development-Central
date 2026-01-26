public class ContentDocumentLinkTriggerHelper {

    //Record Type Id
    public static final Id VoucherRecordTypeId = Schema.SObjectType.Opportunity.getRecordTypeInfosByName().get('Voucher Process').getRecordTypeId();
    public static final Id SOREVoucherRecordTypeId = Schema.SObjectType.Opportunity.getRecordTypeInfosByName().get('SORE Voucher Process').getRecordTypeId();
    
    public static void handleAfterInsert( List<ContentDocumentLink> documentLinks ){
        Set<Id> docIds = getDocIds( documentLinks );
        
        //Set<Id> oppIds = getOpportunityIds(documentLinks);
        updateOpportunitiesDocForms(docIds);
        updateVoucherDocForms(docIds);
        updateSOREVoucherProcess(docIds);
        copyLeadFilesToConvertedContacts(documentLinks);
    }
    
   //Returns set of Documents_Forms__c Ids related to Inserted files
    private static Set<Id> getDocIds( List<ContentDocumentLink> documentLinks ){
         
        Set<Id> docIds = new Set<Id>();
        Schema.DescribeSObjectResult docDescribe = Voucher_Documents__c.SObjectType.getDescribe();
        String docPrefix = docDescribe.getKeyPrefix();
        for( ContentDocumentLink link : documentLinks ){
            
            Boolean isDoc = link.linkedEntityId != null
                && docPrefix != null
                && ((String)link.linkedEntityId).startsWith(docPrefix);
            if( isDoc ){
                docIds.add( link.linkedEntityId );
            }
        }
        return docIds;
    }

    // When a file is added to a converted Lead, copy the link to the converted Contact.
    private static void copyLeadFilesToConvertedContacts(List<ContentDocumentLink> documentLinks) {
        if (documentLinks == null || documentLinks.isEmpty()) {
            return;
        }
        Map<Id, List<ContentDocumentLink>> linksByLeadId = new Map<Id, List<ContentDocumentLink>>();
        Set<Id> leadIds = new Set<Id>();
        for (ContentDocumentLink link : documentLinks) {
            if (link == null || link.LinkedEntityId == null || link.ContentDocumentId == null) {
                continue;
            }
            if (!String.valueOf(link.LinkedEntityId).startsWith('00Q')) {
                continue;
            }
            leadIds.add(link.LinkedEntityId);
            if (!linksByLeadId.containsKey(link.LinkedEntityId)) {
                linksByLeadId.put(link.LinkedEntityId, new List<ContentDocumentLink>());
            }
            linksByLeadId.get(link.LinkedEntityId).add(link);
        }
        if (leadIds.isEmpty()) {
            return;
        }
        Map<Id, Lead> convertedLeads = new Map<Id, Lead>([
            SELECT Id, ConvertedContactId
            FROM Lead
            WHERE Id IN :leadIds
            AND IsConverted = true
            AND ConvertedContactId != null
        ]);
        if (convertedLeads.isEmpty()) {
            return;
        }
        Set<Id> contactIds = new Set<Id>();
        Set<Id> docIds = new Set<Id>();
        for (Id leadId : linksByLeadId.keySet()) {
            Lead lead = convertedLeads.get(leadId);
            if (lead == null) {
                continue;
            }
            contactIds.add(lead.ConvertedContactId);
            for (ContentDocumentLink link : linksByLeadId.get(leadId)) {
                docIds.add(link.ContentDocumentId);
            }
        }
        if (contactIds.isEmpty() || docIds.isEmpty()) {
            return;
        }
        Set<String> existingKeys = new Set<String>();
        for (ContentDocumentLink link : [
            SELECT ContentDocumentId, LinkedEntityId
            FROM ContentDocumentLink
            WHERE LinkedEntityId IN :contactIds
            AND ContentDocumentId IN :docIds
        ]) {
            existingKeys.add(link.LinkedEntityId + ':' + link.ContentDocumentId);
        }
        List<ContentDocumentLink> toInsert = new List<ContentDocumentLink>();
        for (Id leadId : linksByLeadId.keySet()) {
            Lead lead = convertedLeads.get(leadId);
            if (lead == null) {
                continue;
            }
            for (ContentDocumentLink link : linksByLeadId.get(leadId)) {
                String key = lead.ConvertedContactId + ':' + link.ContentDocumentId;
                if (existingKeys.contains(key)) {
                    continue;
                }
                ContentDocumentLink newLink = new ContentDocumentLink();
                newLink.LinkedEntityId = lead.ConvertedContactId;
                newLink.ContentDocumentId = link.ContentDocumentId;
                newLink.ShareType = String.isBlank(link.ShareType) ? 'V' : link.ShareType;
                newLink.Visibility = String.isBlank(link.Visibility) ? 'AllUsers' : link.Visibility;
                toInsert.add(newLink);
            }
        }
        if (!toInsert.isEmpty()) {
            insert toInsert;
        }
    }

    
    //Returns a Map of Opportunity Ids -> Lists of Doc & Forms from the Opps related Voucher
    private static void updateOpportunitiesDocForms(Set<Id> docIds){
        Map<Id, Opportunity> oppsToUpdate = new Map<Id, Opportunity>();
        List<Voucher_Documents__c> docsToUpdate = new List<Voucher_Documents__c>();
        for(Voucher_Documents__c doc:[SELECT Id, Status__c, Document_Name__c, Voucher_Request__c, Voucher_Request__r.RecordTypeId FROM Voucher_Documents__c WHERE Id in :docIds ]){
            Id VRId = doc.Voucher_Request__c;
            if(VRId != null && doc.Voucher_Request__r.RecordTypeId.equals(VoucherRecordTypeId)){
                if(doc.Document_Name__c == 'Proof of Sale Doc (PO, LOI, Other)'){
                    Voucher_Documents__c docToUpdate = new Voucher_Documents__c(
                        Id = doc.Id,
                        Status__c = 'Pending Review'
                    );
                    docsToUpdate.add(docToUpdate);
                    
                    if(!oppsToUpdate.containsKey(VRId)){
                        Opportunity oppToUpdate = new Opportunity(
                            Id = VRId,
                            Purchase_Order_Uploaded__c = true
                        );
                        oppsToUpdate.put(VRId, oppToUpdate);
                    }
                }
            }  
        }
        if(oppsToUpdate != null && !oppsToUpdate.isEmpty()){
            update oppsToUpdate.values();
        }
        if(docsToUpdate != null && !docsToUpdate.isEmpty()){
            update docsToUpdate;
        }
    }
    
    //Updates documents & forms object to reflect Status & Sum
    private static void updateVoucherDocForms( Set<Id> voucherIds ){
        List<Voucher_Documents__c> docs = new List<Voucher_Documents__c>();
        for(Voucher_Documents__c doc : [Select Id, Status__c, Voucher__c,EVSE_Voucher__c, Voucher_Request__c, Voucher_Request__r.RecordTypeId From Voucher_Documents__c where Id in :voucherIds]){
            if((doc.Voucher__c != null || doc.EVSE_Voucher__c != null) && doc.Voucher_Request__r.RecordTypeId.equals(VoucherRecordTypeId)){
                Voucher_Documents__c updateDoc = new Voucher_Documents__c(
                    Id = doc.Id,
                    Status__c = 'Pending Review'
                );
                docs.add(updateDoc);
            }
        }
        if(docs != null && !docs.isEmpty()){
            update docs;
        }
    }
    
    //SORE_Voucher_Process
    private static void updateSOREVoucherProcess(Set<Id> voucherIds) {
        Set<Id> voucherReqId = new Set<Id>();
        List<Voucher_Documents__c> docs = new List<Voucher_Documents__c>();
        List<Opportunity> oppToUpdate = new List<Opportunity>();
        Boolean updateOpp = false;
        
        for(Voucher_Documents__c doc:[SELECT Id, Status__c, Document_Name__c, Voucher_Request__c, Voucher_Request__r.RecordTypeId FROM Voucher_Documents__c WHERE Id IN :voucherIds]) {
            if(doc.Voucher_Request__c != null && doc.Voucher_Request__r.RecordTypeId.equals(SOREVoucherRecordTypeId)) {
                voucherReqId.add(doc.Voucher_Request__c);
                Voucher_Documents__c updateDoc = new Voucher_Documents__c(
                    Id = doc.Id,
                    Status__c = 'Pending Review',
                    Document_Uploaded__c = true
                );
                docs.add(updateDoc);
            }
        }
        if(docs != null && !docs.isEmpty()){
            update docs;
        }
        
        for(Opportunity opp : [SELECT Id, Purchase_Order_Uploaded__c, (SELECT Id, Status__c FROM Voucher_Documents__r) FROM Opportunity WHERE Id IN :voucherReqId]) {
            if(!opp.Voucher_Documents__r.isEmpty()) {
                for(Voucher_Documents__c doc : opp.Voucher_Documents__r) {
                    if(doc.Status__c == 'Pending Review') {
                        updateOpp = true;
                    } else {
                        updateOpp = false;
                    }
                }
            }
            
            if(updateOpp) {
                Opportunity oppRecord = new Opportunity(
                    Id = opp.Id,
                    Purchase_Order_Uploaded__c = true
                );
                oppToUpdate.add(oppRecord);
            }
        }
        
        if(oppToUpdate != null && !oppToUpdate.isEmpty()) {
            update oppToUpdate;
        }
    }
        
}
