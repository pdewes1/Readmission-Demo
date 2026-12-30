@IsTest
private class ReadmitAgentTest {
    static final String GOOD = '{"brief":[{"text":"Home since 2026-12-28 after a heart failure stay.","ids":["F-E001"]},{"text":"Carvedilol is active.","ids":["F-M1"]}],"call_topics":[{"text":"Ask whether a scale is at home.","ids":["F-E001:GAP-WEIGHT"]}]}';

    static List<ReadmitData.Fact> facts() {
        return new List<ReadmitData.Fact>{
            new ReadmitData.Fact('F-E001', 'Encounter', 'Heart failure stay from 2026-12-23 to 2026-12-28'),
            new ReadmitData.Fact('F-M1', 'MedicationRequest', 'carvedilol, status active'),
            new ReadmitData.Fact('F-O1', 'Observation', 'Ejection fraction 28.0 % on 2026-12-24') };
    }
    static ReadmitEvidenceCheck.Result one(String text, String id) {
        return ReadmitEvidenceCheck.check(JSON.serialize(new Map<String, Object>{
            'brief' => new List<Object>{ new Map<String, Object>{ 'text' => text, 'ids' => new List<String>{ id } } } }), facts());
    }
    static void mockPatient(Boolean red) {
        ReadmitData.mockRows = new List<List<List<Object>>>{
            new List<List<Object>>{ new List<Object>{ 'u1', 'Rosa', 'Alvarez', '1948-03-14', 'P001', 'READMIT' } },
            new List<List<Object>>{ new List<Object>{ '2026-12-30', 14.0, 'HIGH', 'P001' } },
            new List<List<Object>>{
                new List<Object>{ 'F-E001', 'Encounter', 'Heart failure stay from 2026-12-23 to 2026-12-28' },
                new List<Object>{ 'F-M1', 'MedicationRequest', 'carvedilol, status active' },
                new List<Object>{ 'F-E001:LACE-L', 'LaceScore', 'Length of stay: 5 days, 4 points' },
                new List<Object>{ 'F-E001:GAP-WEIGHT', 'CareGapRule', 'No weight recorded since discharge' } },
            red ? new List<List<Object>>{ new List<Object>{ 'E001:GAP-WEIGHT' } } : new List<List<Object>>() };
        ReadmitBrief.mockReply = GOOD;
    }
    static String brief(String patient) {
        ReadmitBriefAction.Request r = new ReadmitBriefAction.Request();
        r.patient = patient;
        return ReadmitBriefAction.run(new List<ReadmitBriefAction.Request>{ r })[0].result;
    }

    @IsTest static void acceptsSupportedSentences() {
        Assert.isTrue(one('Ejection fraction was 28% on December 24.', 'F-O1').passed);
    }
    @IsTest static void blocksUnknownFact() {
        Assert.isTrue(one('Carvedilol is active.', 'F-M999').reason.contains('F-M999'));
    }
    @IsTest static void blocksMissingCitation() {
        Assert.isFalse(ReadmitEvidenceCheck.check('{"brief":[{"text":"Doing well.","ids":[]}]}', facts()).passed);
    }
    @IsTest static void blocksChangedNumber() {
        Assert.isTrue(one('Ejection fraction was 38%.', 'F-O1').reason.contains('38'));
    }
    @IsTest static void blocksInventedDrug() {
        Assert.isTrue(one('Metoprolol is active.', 'F-M1').reason.contains('metoprolol'));
    }
    @IsTest static void blocksAdviceAndPrediction() {
        Assert.isFalse(one('Increase the carvedilol dose.', 'F-M1').passed);
        Assert.isFalse(one('The patient is likely to be readmitted.', 'F-E001').passed);
    }
    @IsTest static void blocksBadFormat() {
        Assert.isFalse(ReadmitEvidenceCheck.check('Sorry, I cannot help.', facts()).passed);
        Assert.isFalse(ReadmitEvidenceCheck.check('{"brief":[]}', facts()).passed);
    }
    @IsTest static void briefShowsSummaryAndGaps() {
        mockPatient(false);
        String text = brief('Rosa Alvarez');
        Assert.isTrue(text.contains('evidence check passed') && text.contains('Open care gaps') && text.contains('[F-M1]'), text);
        Assert.isFalse(text.contains('RED FLAG'), text);
    }
    @IsTest static void blockedBriefShowsFactsInstead() {
        mockPatient(true);
        ReadmitBrief.mockReply = GOOD.replace('F-M1', 'F-M9');
        String text = brief('P001');
        Assert.isTrue(text.contains('Summary withheld') && text.contains('carvedilol, status active [F-M1]'), text);
        Assert.isTrue(text.contains('RED FLAG'), 'Red flags must show even when the summary is withheld');
    }
    @IsTest static void modelFailureStillShowsFacts() {
        mockPatient(false);
        ReadmitBrief.mockReply = null;
        Assert.isTrue(brief('P001').contains('Summary withheld'));
    }
    @IsTest static void neverGuessesBetweenPeople() {
        ReadmitData.mockRows = new List<List<List<Object>>>{ new List<List<Object>>{
            new List<Object>{ 'u1', 'Dora', 'Quinn', '1950-01-01', 'P906', 'READMIT' },
            new List<Object>{ 'u2', 'Dana', 'Quinn', '1950-01-01', 'P009', 'READMIT' } } };
        Assert.isTrue(brief('Quinn').startsWith('More than one patient'));
        Assert.isTrue(brief('Nobody').startsWith('No patient found'));
        Assert.isTrue(brief('  ').startsWith('Give a patient'));
    }
    @IsTest static void notOnWorklist() {
        ReadmitData.mockRows = new List<List<List<Object>>>{ new List<List<Object>>{
            new List<Object>{ 'u1', 'Sam', 'Reed', '1950-01-01', 'P011', 'READMIT' } } };
        Assert.isTrue(brief('Sam Reed').contains('not on the discharge worklist'));
    }
    @IsTest static void searchTextCannotChangeTheQuery() {
        Assert.areEqual('x OR 1', ReadmitData.clean('x"; OR (1=)'));
        Assert.areEqual('\'O\'\'Neil\'', ReadmitData.quote('O\'Neil'));
    }
    @IsTest static void explainsScore() {
        mockPatient(false);
        ReadmitScoreAction.Request r = new ReadmitScoreAction.Request();
        r.patient = 'P001';
        Assert.isTrue(ReadmitScoreAction.run(new List<ReadmitScoreAction.Request>{ r })[0].result.contains('4 points [F-E001:LACE-L]'));
        Assert.isTrue(ReadmitScoreAction.run(new List<ReadmitScoreAction.Request>{ r })[0].result.startsWith('No patient found'));
    }
    @IsTest static void listsWorklist() {
        ReadmitData.mockRows = new List<List<List<Object>>>{ new List<List<Object>>{
            new List<Object>{ 'Rosa', 'Alvarez', 'P001', '2020-01-02', 14.0, 'HIGH', 0, 3, 34 } } };
        ReadmitWorklistAction.Request r = new ReadmitWorklistAction.Request();
        r.howMany = 50;
        String text = ReadmitWorklistAction.run(new List<ReadmitWorklistAction.Request>{ r })[0].result;
        Assert.isTrue(text.contains('1 of 34') && text.contains('1. Rosa Alvarez (P001)') && text.contains('past due'), text);
        Assert.isTrue(ReadmitWorklistAction.run(new List<ReadmitWorklistAction.Request>{ r })[0].result.startsWith('No one'));
    }
    @IsTest static void savesOneDraftOnly() {
        ReadmitDraftAction.Request r = new ReadmitDraftAction.Request();
        r.patient = 'P001';
        List<ReadmitDraftAction.Request> requests = new List<ReadmitDraftAction.Request>{ r };
        mockPatient(true);
        ReadmitDraftAction.Response first = ReadmitDraftAction.run(requests)[0];
        mockPatient(true);
        ReadmitDraftAction.Response second = ReadmitDraftAction.run(requests)[0];
        Assert.areEqual(first.draftId, second.draftId);
        Outreach_Draft__c saved = [SELECT Kind__c, Status__c, Evidence_Check__c FROM Outreach_Draft__c];
        Assert.areEqual('Clinician review', saved.Kind__c);
        Assert.areEqual('Draft', saved.Status__c);
        Assert.areEqual('Passed', saved.Evidence_Check__c);
        Assert.isTrue(ReadmitDraftAction.run(requests)[0].result.startsWith('No patient found'));
    }
}
