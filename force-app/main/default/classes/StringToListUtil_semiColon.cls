global class StringToListUtil_semiColon {

    @InvocableMethod
    public static List<List<String>> CheckValues(List<String> inputValues) {
        if (!(inputValues.isEmpty())) {
            String tempStr = inputValues[0];
            List<String> lstNew = tempStr.split(';');
            List<List<String>> finalLst = new List<List<String>>();
            finalLst.add(lstNew);
            return finalLst;
        }
        else {
            return null;
        }
    }
}