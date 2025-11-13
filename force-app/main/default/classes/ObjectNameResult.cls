public class ObjectNameResult {
    public Id rcdId;

    public ObjectNameResult(Id inputId) {
        this.rcdId = inputId;
    }

    public String getObjName(Id recordId) {
        Schema.SObjectType sObjectType = ((Id)recordId).getSObjectType();

        // Retrieve the object name from the SObjectType
        String objectName = sObjectType.getDescribe().getName();
        return objectName;
    }
}