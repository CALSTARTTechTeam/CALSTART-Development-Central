public with sharing class DealerCatalogLinkController {
    
    @InvocableMethod(label='New Dealer Catalog Link' description='Creates a new Dealer Catalog Link record for a collection of Accounts.')
    public static List<Result> createDealerCatalogLinks(List<Request> requestList) {
        List<Result> resultsWrapper = new List<Result>();

        // Guard the top-level list
        if (requestList == null || requestList.isEmpty()) {
            Result r = new Result();
            r.errorMessage = 'No requests were provided.';
            resultsWrapper.add(r);
            return resultsWrapper;
        }

        for (Request request : requestList) {
            Result result = new Result();
            try {
                // Guard each request object
                if (request == null) {
                    throw new IllegalArgumentException('Request payload is null.');
                }
                result = stageLinkingRecords(request, result);
                //List<Dealer_Catalog_Link__c> newLinks = stageLinkingRecords(request);
                //result.stagedRecs = newLinks;
                System.debug('result.stagedRecs: ' + result.stagedRecs);
                System.debug('inactiveLinks: ' + result.inactiveLinks);

                // Set success message
                result.successMessage = result.stagedRecs.size() + ' Dealer Catalog Links are ready to be created.';
            } catch (Exception e) {
                result.errorMessage = e.getMessage();
            }
            System.debug('result.createdLinks: ' + result.stagedRecs);
            System.debug('result: ' + result);

            resultsWrapper.add(result);
            System.debug('resultsWrapper: ' + resultsWrapper);
        }
        return resultsWrapper;
    }

    public static Result stageLinkingRecords(Request request, Result result) {
    //public static List<Dealer_Catalog_Link__c> stageLinkingRecords(Request request) {
        // Validate required inputs early
        if (request == null) {
            throw new IllegalArgumentException('Request is null.');
        }

        // dealerIds guard
        Set<String> dealerIdsSet = new Set<String>();
        if (request.dealerIds != null) {
            for (String idStr : request.dealerIds) {
                if (idStr != null && idStr.trim().length() > 0) {
                    dealerIdsSet.add(idStr);
                }
            }
        }
        if (dealerIdsSet.isEmpty()) {
            // Nothing to do: no dealers to stage
            //return new List<Dealer_Catalog_Link__c>();
            result.stagedRecs = new List<Dealer_Catalog_Link__c>();
            return result;
        }

        // catalogIds guard + normalize first catalog id
        if (request.catalogIds == null || request.catalogIds.isEmpty() || request.catalogIds[0] == null) {
            throw new IllegalArgumentException('catalogIds[0] is required.');
        }
        String catalogId = request.catalogIds[0];

        // Optional sharing type (safe to be null)
        String shareType0 = (request.sharingEntityTypes != null && !request.sharingEntityTypes.isEmpty())
            ? request.sharingEntityTypes[0]
            : null;

        List<Dealer_Catalog_Link__c> stagedRecs = new List<Dealer_Catalog_Link__c>();
        System.debug('request (normalized): dealerIds=' + dealerIdsSet + ', catalogId=' + catalogId + ', shareType0=' + shareType0);

        // Single SOQL for existing active links
        List<Dealer_Catalog_Link__c> existingDCLs = [
            SELECT Id, Catalog__c, Dealer__c, Active__c, Catalog_Access__c, Sharing_Entity_Type__c
            FROM Dealer_Catalog_Link__c
            //WHERE Active__c = true
            WHERE Dealer__c IN :dealerIdsSet
            AND Catalog__c = :catalogId
        ];
        System.debug('existingDCLs: ' + existingDCLs);

        // Map dealers that already have an active link to this catalog
        Map<String, Dealer_Catalog_Link__c> dealerLinkMap = new Map<String, Dealer_Catalog_Link__c>();
        Map<String, Dealer_Catalog_Link__c> dealerInactiveLinkMap = new Map<String, Dealer_Catalog_Link__c>(); // used to capture inactivated links for additional options
        for (Dealer_Catalog_Link__c link : existingDCLs) {
            if (link.Active__c) {
                if (!dealerLinkMap.containsKey(link.Dealer__c)) {
                    dealerLinkMap.put(link.Dealer__c, link);
                }
            } else {
                if (!dealerInactiveLinkMap.containsKey(link.Dealer__c)) {
                    dealerInactiveLinkMap.put(link.Dealer__c, link);
                }
            }            
        }
        System.debug('dealerLinkMap: ' + dealerLinkMap);
        System.debug('dealerInactiveLinkMap: ' + dealerInactiveLinkMap);

        // Join the two maps for processing if not empty
        Map<String, Dealer_Catalog_Link__c> allCurrentDealerLinksMap = new Map<String, Dealer_Catalog_Link__c>();
        if (!dealerLinkMap.isEmpty()) {
            allCurrentDealerLinksMap = dealerLinkMap.deepClone();
            if (!dealerInactiveLinkMap.isEmpty()) {
                allCurrentDealerLinksMap.putAll(dealerInactiveLinkMap);
                result.inactiveLinks = dealerInactiveLinkMap.values();
            }
        } else if (!dealerInactiveLinkMap.isEmpty()) {
            allCurrentDealerLinksMap = dealerInactiveLinkMap.deepClone();
            result.inactiveLinks = dealerInactiveLinkMap.values();
        } else {
            allCurrentDealerLinksMap = new Map<String, Dealer_Catalog_Link__c>();
        }

        // Stage new links for only the dealers missing an active link
        for (String dealerId : dealerIdsSet) {
            if (!allCurrentDealerLinksMap.containsKey(dealerId)) {
            //if (!dealerLinkMap.containsKey(dealerId)) {
                Dealer_Catalog_Link__c dLink = new Dealer_Catalog_Link__c(
                    Dealer__c = dealerId,
                    Catalog__c = catalogId,
                    Catalog_Access__c = request.catalogAccess,
                    Active__c = true,
                    Sharing_Entity_Type__c = shareType0
                );
                stagedRecs.add(dLink);
            }
        }

        System.debug('stagedRecs: ' + stagedRecs);        
        //return stagedRecs;
        result.stagedRecs = stagedRecs;
        return result;
    }

    public class Request {
        @InvocableVariable public List<String> dealerIds;
        @InvocableVariable(label='Catalog IDs' description='List of Catalog IDs to link with the Accounts')
        public List<String> catalogIds;
        @InvocableVariable(label='Catalog Access' description='Access level for the Catalog')
        public String catalogAccess;
        //@InvocableVariable(label='Dealer User Ids' description='List of Dealer User IDs to create Dealer Catalog Links for')
        //public List<String> dealerUserIds;
        //@InvocableVariable(label='Users' description='List of Users to create Dealer Catalog Links for')
        //public List<User> users;
        @InvocableVariable public List<String> sharingEntityTypes;
        @InvocableVariable public List<String> sharingEntityNames;
    }

    public class Result {
        @InvocableVariable(label='Success Message') public String successMessage;
        @InvocableVariable(label='Error Message') public String errorMessage;
        @InvocableVariable(label='Currently Inactive Dealer Catalog Link records') 
        public List<Dealer_Catalog_Link__c> inactiveLinks;
        //@InvocableVariable(label='Created Dealer Catalog Link records')
        //public List<Dealer_Catalog_Link__c> createdLinks;
        @InvocableVariable public List<Dealer_Catalog_Link__c> stagedRecs;
        //@InvocableVariable(label='Filtered Vehicles') public List<Product2> filteredVehicles;
    }
}