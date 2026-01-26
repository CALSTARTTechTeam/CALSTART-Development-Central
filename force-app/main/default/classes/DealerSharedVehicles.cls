public with sharing class DealerSharedVehicles {
    
    // @AuraEnabled annotation exposes this class to Lightning components and Aura components
    @AuraEnabled
    public String dealerId;
   
    @AuraEnabled
    public List<Product2> sharedVehicles;

    @AuraEnabled
    public List<Product2> filteredVehicles;

    @AuraEnabled
    public List<String> catalogIds;

    // Define a structure of the Apex-Defined Variable
    public DealerSharedVehicles(
        String dealerId, 
        List<Product2> sharedVehicles,
        List<Product2> filteredVehicles,
        List<String> catalogIds
    ) {
        this.dealerId = dealerId;
        this.sharedVehicles = sharedVehicles;
        this.filteredVehicles = filteredVehicles;
        this.catalogIds = catalogIds;
    }

    // Required no-argument constructor
    public DealerSharedVehicles() {
    }
}