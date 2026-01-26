public with sharing class ReturnSharedVehicles {
    
    @InvocableMethod(label='Get Shared Vehicles' description='Returns a list of vehicles shared to a dealer')
    public static List<Result> getSharedVehicles(List<Request> requests) {
        List<Result> results = new List<Result>();       
        for(Request request : requests) {
            Result result = new Result();
            System.debug('Request: ' + request + '|| Result: ' + result);
            try {
                DealerSharedVehicles resultVehicles = getSharedVehicles(request);
                System.debug('resultVehicles: ' + resultVehicles);
                result.sharedVehicles = resultVehicles;
            } catch (Exception e) {
                result.errorMessage = e.getMessage();
            }
            results.add(result);
        }
        return results;
    }
    
    public static DealerSharedVehicles getSharedVehicles(Request request) {
        String dealerId = request.dealerId;
        String voucherCategory = request.voucherCategory;
        Opportunity vr = [
            SELECT Id, Vocation__c, Voucher_Category__c
            FROM Opportunity 
            WHERE Id = :request.voucherRequestId
            LIMIT 1
        ];
        System.debug('vr: ' + vr);
        
        DealerSharedVehicles dSharedVehicles = new DealerSharedVehicles();
        // First get the list of Dealer Catalog Links for the Dealer
        Map<String, List<String>> resourceMap = new Map<String, List<String>>();
        resourceMap.put('CatalogIds', new List<String>());
        
        List<String> catalogIds = resourceMap.get('CatalogIds');
        for (Dealer_Catalog_Link__c[] dcls : [SELECT Id, Catalog__c, Catalog__r.Name, Catalog__r.IsStandard
                                              FROM Dealer_Catalog_Link__c
                                              WHERE Dealer__c = :dealerId
                                              AND Active__c = true
                                              AND Catalog_Access__c = 'Use'
                                              AND Catalog__r.IsStandard != true
                                             ]) {                                                    
                                                 for (Dealer_Catalog_Link__c dcl : dcls) {
                                                     if (dcl.Catalog__c != null) {
                                                         if (!catalogIds.contains(dcl.Catalog__c)) {
                                                             catalogIds.add(dcl.Catalog__c);
                                                         }
                                                     }
                                                 }
                                             }
        resourceMap.get('CatalogIds').addAll(catalogIds);
        dSharedVehicles.catalogIds = new List<String>(catalogIds);
        System.debug('dSharedVehicles.catalogIds: ' + dSharedVehicles.catalogIds);
        System.debug('resourceMap: ' + resourceMap);
        
        // Then get the list of Active Vehicles in the Catalogs shared with the Dealer
        if (resourceMap.get('CatalogIds').size() > 0) {
            catalogIds = resourceMap.get('CatalogIds');
            Set<String> vIds = new Set<String>();
            resourceMap.put('PricebookEntryIds', new List<String>());
            for (PricebookEntry[] pbes : [SELECT Id, Product2Id, Product2.Name, IsActive
                                          FROM PricebookEntry 
                                          WHERE IsActive = true
                                          AND Product2.IsActive = true
                                          AND Pricebook2Id IN :catalogIds]) {                                            
                                              for (PricebookEntry pbe : pbes) {
                                                  resourceMap.get('PricebookEntryIds').add(pbe.Id);
                                                  if (!vIds.contains(pbe.Product2Id)) {
                                                      vIds.add(pbe.Product2Id);
                                                  }
                                              }
                                          }
            resourceMap.put('VehicleIds', new List<String>(vIds));
        }
        
        List<Product2> allActiveSharedVehicles = [
            SELECT Id, Vehicle_Types__c, Name, Vehicle_Manufacturer__c, Equipment_Manufacturer__c, Engine__c, Model_Year__c,Battery__c, Vehicle_Class__c, Vehicle_Class_s__c, Vehicle_Type_s__c
            FROM Product2
            WHERE IsActive = true
            AND Id IN :resourceMap.get('VehicleIds')
        ];

        dSharedVehicles.sharedVehicles = allActiveSharedVehicles;
        
        Map<String, List<String>> vehicleTypesMap = new Map<String, List<String>>();
        Map<String, List<Product2>> vehiclesByTypeMap = new Map<String, List<Product2>>();
        Map<String, List<Id>> vMap = new Map<String, List<Id>>();
        Set<Product2> workingList = new Set<Product2>();
        
        List<List<String>> vClassLists = new List<List<String>>();
        Set<String> vTypesList = new Set<String>();
        for (Product2 v : allActiveSharedVehicles) {
            if (v.Vehicle_Type_s__c != null && v.Vehicle_Type_s__c.contains(';')) {
                List<String> vTypes = v.Vehicle_Type_s__c.split(';');
                //vehicleTypesMap.put(v.Id, vTypes);                
                for (String vt : vTypes) {
                    if (vMap.containsKey(vt)) {
                        vMap.get(vt).add(v.Id);
                    } else {
                        vMap.put(vt, new List<Id>{v.Id});
                    }
                    /*if (vehiclesByTypeMap.containsKey(vt)) {
                        vehiclesByTypeMap.get(vt).add(v);
                    } else {
                        vehiclesByTypeMap.put(vt, new List<Product2>{v});
                    }*/
                    vTypesList.add(vt);
                }                
            } else if (v.Vehicle_Type_s__c != null) {
                if (vMap.containsKey(v.Vehicle_Type_s__c)) {
                    vMap.get(v.Vehicle_Type_s__c).add(v.Id);
                } else {
                    vMap.put(v.Vehicle_Type_s__c, new List<Id>{v.Id});
                }
                vTypesList.add(v.Vehicle_Type_s__c);
                /*vehicleTypesMap.put(v.Id, new List<String>{v.Vehicle_Type_s__c});                
                if (vehiclesByTypeMap.containsKey(v.Vehicle_Type_s__c)) {
                    vehiclesByTypeMap.get(v.Vehicle_Type_s__c).add(v);
                } else {
                    vehiclesByTypeMap.put(v.Vehicle_Type_s__c, new List<Product2>{v});
                }*/
            }
            //System.debug('vMap.keySet1: ' +vMap.keySet());

            if (v.Vehicle_Class_s__c != null && v.Vehicle_Class_s__c.contains(';')) {
                List<String> vClasses = v.Vehicle_Class_s__c.split(';');
                //vClassLists.add(vClasses);
                v.Vehicle_Class__c = vClasses[0];
                workingList.add(v);
                for (String vc : vClasses) {
                    if (vMap.containsKey(vc)) {
                        if (vMap.containsKey(vc)) {
                            vMap.get(vc).add(v.Id);
                        } else {
                            vMap.put(vc, new List<Id>{v.Id});
                        }
                    } else {
                        vMap.put(vc, new List<Id>{v.Id});
                    }                   
                }
            } else if (v.Vehicle_Class_s__c != null) {
                if (vMap.containsKey(v.Vehicle_Class_s__c)) {
                    vMap.get(v.Vehicle_Class_s__c).add(v.Id);
                } else {
                    vMap.put(v.Vehicle_Class_s__c, new List<Id>{v.Id});
                }

                vClassLists.add(new List<String>{v.Vehicle_Class_s__c});
                v.Vehicle_Class__c = v.Vehicle_Class_s__c;
                workingList.add(v);
            }
        }
        System.debug('vMap.keySet2: ' +vMap.keySet());
        System.debug('vehiclesByTypeMap: ' + vehiclesByTypeMap);
        System.debug('vTypesList: ' + vTypesList);
        
        /*dSharedVehicles.sharedVehicles = new List<Product2>([SELECT Id, Vehicle_Types__c, Name, Vehicle_Manufacturer__c, Equipment_Manufacturer__c, Engine__c, Model_Year__c,Battery__c, Vehicle_Class__c, Vehicle_Class_s__c, Vehicle_Type_s__c
                                                             FROM Product2
                                                             WHERE Id IN :workingList
                                                             ORDER BY Vehicle_Class__c, Vehicle_Manufacturer__c, Name]);
        System.debug('dSharedVehicles.sharedVehicles: ' + dSharedVehicles.sharedVehicles);*/
        
        Set<Product2> filteredVSet = new Set<Product2>();
        // Now filter the list of vehicles if vehicle types were provided in the request
        if (request.vehicleTypes != null && request.vehicleTypes.size() > 0) {
            //List<String> vIdsForQuery = new List<String>();
            for (String reqVType : request.vehicleTypes) {
                List<Id> vIds = vMap.get(reqVType);
                if (vIds != null) {
                    List<Product2> filteredVList = [
                        SELECT Id, Vehicle_Types__c, Name, Vehicle_Manufacturer__c, Equipment_Manufacturer__c, Engine__c, Model_Year__c,Battery__c, Vehicle_Class__c, Vehicle_Class_s__c, Vehicle_Type_s__c
                        FROM Product2
                        WHERE IsActive = true
                        AND Id IN :vIds
                    ];
                    filteredVSet.addAll(filteredVList);
                }
                /*System.debug('reqVType: ' + reqVType);
                System.debug('vehicleTypesMap: ' + vehicleTypesMap.get(reqVType));
                if (vehiclesByTypeMap.containsKey(reqVType)) {
                    
                    filteredVSet.addAll(vehiclesByTypeMap.get(reqVType));
                }*/
            }
            dSharedVehicles.filteredVehicles = new List<Product2>(filteredVSet);
            System.debug('dSharedVehicles.filteredVehicles: ' + dSharedVehicles.filteredVehicles);
            
            //dSharedVehicles.filteredVehicles = new List<Product2>();
            /*if (request.voucherCategory == 'ePTO Voucher') {
                // For ePTO Vouchers, we catagorize them based on battery size instead of vehicle class
                dSharedVehicles.filteredVehicles = [
                    SELECT Id, Vehicle_Types__c, Name, Vehicle_Manufacturer__c, Equipment_Manufacturer__c, Engine__c, Model_Year__c,Battery__c, Vehicle_Class__c, Vehicle_Class_s__c, Vehicle_Type_s__c
                    FROM Product2
                    WHERE IsActive = true
                    AND Id IN :filteredVSet
                    ORDER BY Battery__c, Vehicle_Manufacturer__c, Name
                                                   ];
            } else if (request.queryOnly2bClass) {
                dSharedVehicles.filteredVehicles = [
                    SELECT Id, Vehicle_Types__c, Name, Vehicle_Manufacturer__c, Equipment_Manufacturer__c, Engine__c, Model_Year__c,Battery__c, Vehicle_Class__c, Vehicle_Class_s__c, Vehicle_Type_s__c
                    FROM Product2
                    WHERE IsActive = true                    
                    AND Vehicle_Class_s__c INCLUDES('2b')
                    AND Id IN :filteredVSet
                    ORDER BY Vehicle_Class__c, Vehicle_Manufacturer__c, Name
                ];
            } else {
                dSharedVehicles.filteredVehicles = [
                    SELECT Id, Vehicle_Types__c, Name, Vehicle_Manufacturer__c, Equipment_Manufacturer__c, Engine__c, Model_Year__c,Battery__c, Vehicle_Class__c, Vehicle_Class_s__c, Vehicle_Type_s__c
                    FROM Product2
                    WHERE IsActive = true
                    AND Id IN :filteredVSet
                    ORDER BY Vehicle_Class__c, Vehicle_Manufacturer__c, Name
                ];
            }
            System.debug('dSharedVehicles.filteredVehicles: ' + dSharedVehicles.filteredVehicles);*/
        }
        return dSharedVehicles;

       /* } /*else if (request.vehicleType != null) {
            List<Product2> filteredVehicles = new List<Product2>();
            for (Product2 v : dSharedVehicles.sharedVehicles) {
                if (v.Vehicle_Types__c != null && v.Vehicle_Types__c.contains(request.vehicleType)) {
                    filteredVehicles.add(v);
                }
            }
            dSharedVehicles.filteredVehicles = filteredVehicles;
            System.debug('dSharedVehicles.filteredVehicles: ' + dSharedVehicles.filteredVehicles);
            return dSharedVehicles;
        } else {
            dSharedVehicles.filteredVehicles = dSharedVehicles.sharedVehicles;
            System.debug('dSharedVehicles.filteredVehicles: ' + dSharedVehicles.filteredVehicles);
            return dSharedVehicles;
        }*/
    }
    
    public class Request {        
        @InvocableVariable
        public String dealerId;
        
        @InvocableVariable
        public String voucherRequestId;
        
        @InvocableVariable
        public String voucherCategory;
        
        @InvocableVariable
        public String vehicleType;
        
        @InvocableVariable
        public List<String> vehicleTypes;

        @InvocableVariable
        public Boolean queryOnly2bClass;
    }
    
    public class Result {
        @InvocableVariable
        public List<Product2> vehicles;
        
        @InvocableVariable
        public String errorMessage;
        
        @InvocableVariable
        public DealerSharedVehicles sharedVehicles;
    }
}