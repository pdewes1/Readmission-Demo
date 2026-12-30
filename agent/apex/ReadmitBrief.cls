/** Builds the brief: rules supply red flags, gaps and the score; the model writes a cited summary; the check decides if it is shown. */
public with sharing class ReadmitBrief {
    public class Output { public ReadmitData.Person person; public String text; public String evidence; }

    @TestVisible private static String mockReply;

    public static Output build(String search) {
        Output out = new Output();
        out.person = ReadmitData.load(search);
        ReadmitEvidenceCheck.Result result;
        try {
            result = ReadmitEvidenceCheck.check(ask(out.person), out.person.facts);
        } catch (Exception e) {
            result = new ReadmitEvidenceCheck.Result();
            result.passed = false;
            result.reason = 'the model was unavailable';
        }
        out.evidence = result.passed ? 'Passed' : ('Blocked: ' + result.reason).left(255);
        out.text = render(out.person, result);
        return out;
    }

    static String render(ReadmitData.Person person, ReadmitEvidenceCheck.Result result) {
        List<String> lines = new List<String>{
            person.name + ' (' + person.reference + ')',
            'Contact due ' + String.valueOf(person.contactDue) + '. LACE ' + person.lace + ', ' + person.tier + '.' };

        List<String> red = new List<String>(), gaps = new List<String>();
        Set<String> kinds = new Set<String>();
        for (ReadmitData.Fact fact : person.facts) {
            kinds.add(fact.kind);
            if (fact.kind == 'CareGapRule') (person.redRules.contains(fact.id) ? red : gaps).add('- ' + cite(fact));
        }
        if (!red.isEmpty()) {
            lines.add('\nRED FLAG: contact a clinician before outreach');
            lines.addAll(red);
        }
        if (result.passed) {
            lines.add('\nSummary (evidence check passed)');
            for (ReadmitEvidenceCheck.Line line : result.draft.brief) lines.add('- ' + line.text + ' [' + String.join(line.ids, ', ') + ']');
        } else {
            lines.add('\nSummary withheld: ' + result.reason + '. Recorded facts instead:');
            for (ReadmitData.Fact fact : person.facts) {
                if (fact.kind != 'CareGapRule' && fact.kind != 'LaceScore') lines.add('- ' + cite(fact));
            }
        }
        if (!gaps.isEmpty()) {
            lines.add('\nOpen care gaps');
            lines.addAll(gaps);
        }
        if (result.passed && result.draft.call_topics != null && !result.draft.call_topics.isEmpty()) {
            lines.add('\nAsk on the call');
            for (ReadmitEvidenceCheck.Line line : result.draft.call_topics) lines.add('- ' + line.text + ' [' + String.join(line.ids, ', ') + ']');
        }
        if (!kinds.contains('Appointment')) lines.add('\nNot in record: any follow-up appointment.');
        return String.join(lines, '\n');
    }

    static String cite(ReadmitData.Fact fact) { return fact.text + ' [' + fact.id + ']'; }

    /** The model gets facts and IDs only: no name, birth date, phone or record number. */
    static String ask(ReadmitData.Person person) {
        if (Test.isRunningTest()) return mockReply;
        List<String> facts = new List<String>();
        for (ReadmitData.Fact fact : person.facts) facts.add('[' + fact.id + '] ' + fact.kind + ': ' + fact.text);
        ConnectApi.WrappedValue value = new ConnectApi.WrappedValue();
        value.value = String.join(facts, '\n');
        ConnectApi.EinsteinPromptTemplateGenerationsInput input = new ConnectApi.EinsteinPromptTemplateGenerationsInput();
        input.additionalConfig = new ConnectApi.EinsteinLlmAdditionalConfigInput();
        input.additionalConfig.applicationName = 'PromptTemplateGenerationsInvocable';
        input.isPreview = false;
        input.inputParams = new Map<String, ConnectApi.WrappedValue>{ 'Input:Facts' => value };
        return ConnectApi.EinsteinLLM.generateMessagesForPromptTemplate('Readmission_Outreach_Brief', input).generations[0].text;
    }
}
