/** Reads the matched patient, worklist row, red flags and citable facts from Data 360. */
public with sharing class ReadmitData {
    public class PatientException extends Exception {}

    public class Fact {
        public String id; public String kind; public String text;
        public Fact(String id, String kind, String text) { this.id = id; this.kind = kind; this.text = text; }
    }
    public class Person {
        public String unifiedId; public String name; public String reference;
        public Date contactDue; public Integer lace; public String tier;
        public List<Fact> facts = new List<Fact>();
        public Set<String> redRules = new Set<String>();
        public List<String> crmIds = new List<String>();
    }

    /** Tests queue result sets here, because Data 360 cannot be called from a test. */
    @TestVisible private static List<List<List<Object>>> mockRows;

    static final String LINKED =
        ' JOIN "ssot__Patient__dlm" p ON p."ssot__Id__c" = x."Patient_Id__c"' +
        ' JOIN "UnifiedLinkssotIndividualPt01__dlm" l ON l."SourceRecordId__c" = p."Individual_Id__c"';

    public static Person load(String search) {
        Person person = find(search);
        String byPerson = ' WHERE l."UnifiedRecordId__c" = ' + quote(person.unifiedId);

        List<List<Object>> work = query('SELECT x."Contact_Due_Date__c", x."Lace_Total__c", x."Risk_Tier__c", p."Individual_Id__c"' +
            ' FROM "Discharge_Worklist__dlm" x' + LINKED + byPerson);
        if (work.isEmpty()) {
            throw new PatientException(person.name + ' is not on the discharge worklist, so there is no brief to show.');
        }
        person.contactDue = toDate(work[0][0]);
        person.lace = Decimal.valueOf(String.valueOf(work[0][1])).intValue();
        person.tier = (String) work[0][2];
        person.reference = (String) work[0][3];

        for (List<Object> row : query('SELECT x."Id__c", x."Source_Type__c", x."Fact_Text__c" FROM "Clinical_Fact__dlm" x' +
                LINKED + byPerson + ' ORDER BY x."Source_Type__c", x."Id__c"')) {
            person.facts.add(new Fact((String) row[0], (String) row[1], (String) row[2]));
        }
        // Salesforce holds a copy of some gaps. Only the live Snowflake rows count.
        for (List<Object> row : query('SELECT x."Id__c" FROM "Care_Gap__dlm" x' + LINKED + byPerson +
                ' AND x."DataSourceObject__c" = \'READMIT\' AND x."Severity__c" = \'RED\'')) {
            person.redRules.add('F-' + (String) row[0]);
        }
        return person;
    }

    /** Accepts a full name, a last name or a patient ID. Never guesses between two people. */
    static Person find(String search) {
        String term = clean(search);
        if (String.isBlank(term)) throw new PatientException('Give a patient name or ID.');
        String q = quote(term.toUpperCase());
        Map<String, Person> found = new Map<String, Person>();
        Map<String, String> births = new Map<String, String>();
        String matched = '(SELECT l2."UnifiedRecordId__c" FROM "ssot__Individual__dlm" i2' +
            ' JOIN "UnifiedLinkssotIndividualPt01__dlm" l2 ON l2."SourceRecordId__c" = i2."ssot__Id__c"' +
            ' WHERE upper(i2."ssot__FirstName__c" || \' \' || i2."ssot__LastName__c") = ' + q +
            ' OR upper(i2."ssot__LastName__c") = ' + q + ' OR upper(i2."ssot__Id__c") = ' + q + ')';
        for (List<Object> row : query('SELECT l."UnifiedRecordId__c", i."ssot__FirstName__c", i."ssot__LastName__c",' +
                ' i."ssot__BirthDt__c", i."ssot__Id__c", i."ssot__DataSourceObjectId__c" FROM "ssot__Individual__dlm" i' +
                ' JOIN "UnifiedLinkssotIndividualPt01__dlm" l ON l."SourceRecordId__c" = i."ssot__Id__c"' +
                ' WHERE l."UnifiedRecordId__c" IN ' + matched + ' ORDER BY i."ssot__Id__c"')) {
            String key = (String) row[0];
            if (!found.containsKey(key)) {
                Person p = new Person();
                p.unifiedId = key;
                p.name = row[1] + ' ' + row[2];
                found.put(key, p);
                births.put(key, String.valueOf(row[3]));
            }
            if (row[5] == 'Patient__c') found.get(key).crmIds.add((String) row[4]);
        }
        if (found.isEmpty()) throw new PatientException('No patient found for "' + term + '". Check the spelling or use the patient ID.');
        if (found.size() > 1) {
            List<String> choices = new List<String>();
            for (String key : found.keySet()) choices.add(found.get(key).name + ', born ' + births.get(key).left(4));
            choices.sort();
            throw new PatientException('More than one patient matches "' + term + '": ' + String.join(choices, '; ') + '. Use the full name or patient ID.');
        }
        return found.values()[0];
    }

    public static List<List<Object>> worklist(Integer howMany) {
        return query('SELECT i."ssot__FirstName__c", i."ssot__LastName__c", p."Individual_Id__c", x."Contact_Due_Date__c",' +
            ' x."Lace_Total__c", x."Risk_Tier__c", x."Red_Flag_Count__c", x."Care_Gap_Count__c", count(*) OVER ()' +
            ' FROM "Discharge_Worklist__dlm" x JOIN "ssot__Patient__dlm" p ON p."ssot__Id__c" = x."Patient_Id__c"' +
            ' JOIN "ssot__Individual__dlm" i ON i."ssot__Id__c" = p."Individual_Id__c"' +
            ' ORDER BY x."Priority__c", x."Contact_Due_Date__c", x."Lace_Total__c" DESC, x."Id__c" LIMIT ' + howMany);
    }

    static List<List<Object>> query(String statement) {
        if (Test.isRunningTest()) return mockRows == null || mockRows.isEmpty() ? new List<List<Object>>() : mockRows.remove(0);
        ConnectApi.CdpQueryInput input = new ConnectApi.CdpQueryInput();
        input.sql = statement;
        List<List<Object>> rows = new List<List<Object>>();
        for (ConnectApi.CdpQueryV2Row row : ConnectApi.CdpQuery.queryAnsiSqlV2(input).data) rows.add(row.rowData);
        return rows;
    }

    /** Letters, digits, spaces, hyphens, periods and apostrophes only. */
    @TestVisible static String clean(String value) {
        return value == null ? '' : value.replaceAll('[^\\p{L}0-9 \'.-]', '').trim().left(80);
    }
    @TestVisible static String quote(String value) { return '\'' + value.replace('\'', '\'\'') + '\''; }
    static Date toDate(Object value) { return value == null ? null : Date.valueOf(String.valueOf(value).left(10)); }
}
