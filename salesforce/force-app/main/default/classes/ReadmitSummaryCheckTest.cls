@IsTest
private class ReadmitSummaryCheckTest {
    static ReadmitSummaryCheck.Response check(String reply) {
        ReadmitSummaryCheck.Request r = new ReadmitSummaryCheck.Request();
        r.reply = reply;
        r.factIds = new List<String>{ 'F-E001', 'F-M1', 'F-O1' };
        r.factTexts = new List<String>{ 'Heart failure stay from 2026-12-23 to 2026-12-28', 'carvedilol, status active', 'Ejection fraction 28.0 % on 2026-12-24' };
        return ReadmitSummaryCheck.run(new List<ReadmitSummaryCheck.Request>{ r })[0];
    }
    static ReadmitSummaryCheck.Response one(String text, String id) {
        return check(JSON.serialize(new Map<String, Object>{
            'brief' => new List<Object>{ new Map<String, Object>{ 'text' => text, 'ids' => new List<String>{ id } } } }));
    }
    @IsTest static void acceptsSupportedSentences() {
        ReadmitSummaryCheck.Response r = one('Ejection fraction was 28% on December 24.', 'F-O1');
        Assert.isTrue(r.passed, r.reason);
        Assert.areEqual('- Ejection fraction was 28% on December 24. [F-O1]', r.summary);
        Assert.isNull(r.topics);
    }
    @IsTest static void returnsCallTopics() {
        Assert.areEqual('- Ask about carvedilol. [F-M1]', check('{"brief":[{"text":"Carvedilol is active.","ids":["F-M1"]}],"call_topics":[{"text":"Ask about carvedilol.","ids":["F-M1"]}]}').topics);
    }
    @IsTest static void blocksUnknownFact() { Assert.isTrue(one('Carvedilol is active.', 'F-M999').reason.contains('F-M999')); }
    @IsTest static void blocksMissingCitation() { Assert.isFalse(check('{"brief":[{"text":"Doing well.","ids":[]}]}').passed); }
    @IsTest static void blocksChangedNumber() { Assert.isTrue(one('Ejection fraction was 38%.', 'F-O1').reason.contains('38')); }
    @IsTest static void blocksInventedDrug() { Assert.isTrue(one('Metoprolol is active.', 'F-M1').reason.contains('metoprolol')); }
    @IsTest static void blocksAdviceAndPrediction() {
        Assert.isFalse(one('Increase the carvedilol dose.', 'F-M1').passed);
        Assert.isFalse(one('The patient is likely to be readmitted.', 'F-E001').passed);
    }
    @IsTest static void blocksDrugsOutsideTheList() {
        for (String drug : new List<String>{ 'Amiodarone', 'Aspirin', 'Semaglutide', 'Atorvastatin', 'Edoxaban' }) Assert.isFalse(one(drug + ' is active.', 'F-M1').passed, drug);
    }
    @IsTest static void blocksJudgementsAndStatusChanges() {
        for (String text : new List<String>{ 'The patient should see a doctor.', 'The patient is at high risk of readmission.', 'Carvedilol was stopped.',
            'The patient would benefit from a beta blocker.', 'The heart failure is getting worse.', 'Hold carvedilol until the visit.' }) Assert.isFalse(one(text, 'F-M1').passed, text);
    }
    @IsTest static void blocksSentencesWithNoFact() { Assert.isFalse(one('...', 'F-M1').passed); }
    @IsTest static void blocksHiddenNumbersAndMarkup() {
        Assert.isFalse(one('The stay lasted six days.', 'F-E001').passed);
        Assert.isFalse(one('The stay ended in March.', 'F-E001').passed);
        Assert.isFalse(one('Ejection fraction was \uFF13\uFF18 percent.', 'F-O1').passed);
        Assert.isFalse(one('<b>Carvedilol</b> is active.', 'F-M1').passed);
    }
    @IsTest static void acceptsNumberWordsTheFactsHold() { Assert.isTrue(one('Ejection fraction was 28 percent.', 'F-O1').passed); }
    @IsTest static void blocksTopicsThatAreNotQuestions() {
        Assert.isFalse(check('{"brief":[{"text":"Carvedilol is active.","ids":["F-M1"]}],"call_topics":[{"text":"Ask the patient to get new medicines.","ids":["F-M1"]}]}').passed);
    }
    @IsTest static void blocksComments() { Assert.isTrue(one('The nurse may wish to review this.', 'F-M1').reason.contains('nurse')); }
    @IsTest static void blocksBadFormat() {
        Assert.isFalse(check('Sorry, I cannot help.').passed);
        Assert.isFalse(check('{"brief":[]}').passed);
        Assert.isFalse(check(null).passed);
        Assert.isNull(check(null).summary);
    }
    @IsTest static void blocksWhenFactsAreMissing() {
        Assert.isFalse(ReadmitSummaryCheck.run(new List<ReadmitSummaryCheck.Request>{ new ReadmitSummaryCheck.Request() })[0].passed);
    }
}
