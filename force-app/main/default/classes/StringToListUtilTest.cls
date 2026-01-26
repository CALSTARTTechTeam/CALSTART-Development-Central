@isTest
public class StringToListUtilTest {

    @isTest
    static void splitsValuesWhenInputHasData() {
        List<String> tempLst = new List<String>{'first;second;third'};

        List<List<String>> results = StringToListUtil_semiColon.CheckValues(tempLst);

        System.assertNotEquals(null, results, 'Expected a list of lists to be returned');
        System.assertEquals(1, results.size(), 'Only one list should be returned');
        System.assertEquals(3, results[0].size(), 'Input string should be split into three elements');
        System.assertEquals('first', results[0][0]);
        System.assertEquals('second', results[0][1]);
        System.assertEquals('third', results[0][2]);
    }

    @isTest
    static void returnsNullWhenInputIsEmpty() {
        List<String> tempLst = new List<String>();

        List<List<String>> results = StringToListUtil_semiColon.CheckValues(tempLst);

        System.assertEquals(null, results, 'Method should return null when no input values are provided');
    }
}