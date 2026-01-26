@RestResource(urlMapping='/WazipVehicleDataAPI/*')

global with sharing class WazipVehicleData_Utils {

    /*
    global get/set access to resources (Endpoint, Username, Password, etc.)
    global static ***
    */

    @future(callout=true)
    global static void calloutToWazipVehicleDataAPI(List<Id> vehicleIdList) {

        List<Product2> vehicleList = [
            SELECT Id, Name, Vehicle_Year__c, Vehicle_Make__c, Vehicle_Model__c, Vehicle_VIN__c, Vehicle_Stock_Number__c, 
                Vehicle_Stock_Number__c, Vehicle_Stock_Number__c, Vehicle_Stock_Number__c, Vehicle_Stock_Number
}