/**
 * Blocks an AI summary unless every sentence is backed by the facts it cites. Fails closed.
 * This is the only Apex in the agent: Flow has no way to parse the reply and compare numbers and drug names.
 */
public with sharing class ReadmitSummaryCheck {
    public class Request {
        @InvocableVariable(label='Model reply' description='The JSON the prompt template returned')
        public String reply;
        @InvocableVariable(label='Fact IDs' description='IDs of the facts the model was given')
        public List<String> factIds;
        @InvocableVariable(label='Fact texts' description='Text of each fact, in the same order as the IDs')
        public List<String> factTexts;
    }
    public class Response {
        @InvocableVariable(label='Passed') public Boolean passed = false;
        @InvocableVariable(label='Reason blocked') public String reason;
        @InvocableVariable(label='Summary lines') public String summary;
        @InvocableVariable(label='Call topic lines') public String topics;
    }
    class Line { String text; List<String> ids; }
    class Draft { List<Line> brief; List<Line> call_topics; }

    // Every word must come from the cited facts or from this list of words that only join or introduce a recorded fact.
    // A list of forbidden words was tried first and missed 26 of 32 new test sentences; see validation/requirements-tests.md.
    static final Set<String> NEUTRAL = new Set<String>((
        'a an the and or as at by for from in of on to with is was are were be been being has had have this that these its it ' +
        'which whose during between through until after before since while also each both there most same latest last recent ' +
        'recently current currently patient patients s their they them record records recorded recording list lists listed show ' +
        'shows shown note notes mention mentions mentioned say says state states stated document documented describe describes ' +
        'described report reported item items entry medication medications medicine medicines drug status reason dated date dates ' +
        'day days reading measured measurement admitted admission discharge discharged hospital hospitalization stay stays ran ' +
        'lasted visit visits appointment appointments scheduled taken request requests encounter calls among either neither ' +
        'including any names sets include includes included value values file dated ' +
        'medicationrequest observation gap').split(' '));
    // Extra words allowed only in call topics, which must be questions.
    static final Set<String> QUESTION_WORDS = new Set<String>((
        'ask whether what how when where if who anyone someone can able plan plans planned planning arrange arranged arrangement ' +
        'arrangements arranging make makes made making get gets getting got going go attend attended attending attendance reach ' +
        'place home themselves own weigh weighs weighed weighing weight weights scale body check checked review reviewed ' +
        'reviewing full complete new changes take care team member clinic staff help helps helped need needs needed support available ' +
        'ability possible difficult difficulty easier feasible barriers aware know knows understand understanding explained ' +
        'questions anything something about would does do did returning leaving gone over against part all so far yet next used ' +
        'using uses takes taking daily routine regularly call cancellation reschedule rescheduled another transportation ride ' +
        'travel exist process chance given shared result clinician now').split(' '));
    static final Pattern QUESTION = Pattern.compile(
        '^(ask (the patient )?(to describe|whether|what|which|how|if|when|where|who|about|for)|what|which|how|has|have|does|is|are|whether|when|who)\\b');
    // Links, markup, IDs written into the text, and digits from other alphabets, which the number check would not see.
    static final Pattern UNSAFE = Pattern.compile('[<>\\[\\]]|https?:|www|[\\p{Nd}&&[^0-9]]');
    static final Map<String, Decimal> NUMBER_WORDS = new Map<String, Decimal>{
        'two' => 2, 'three' => 3, 'four' => 4, 'five' => 5, 'six' => 6, 'seven' => 7, 'eight' => 8, 'nine' => 9, 'ten' => 10 };
    static final List<String> MONTHS = new List<String>{ 'january', 'february', 'march', 'april', 'may', 'june', 'july',
        'august', 'september', 'october', 'november', 'december' };
    static final Pattern NUMBERS = Pattern.compile('\\d+(\\.\\d+)?');

    @InvocableMethod(label='Check Summary Evidence' description='Checks that every sentence of an AI summary is backed by the facts it cites. Changes nothing.')
    public static List<Response> run(List<Request> requests) {
        List<Response> responses = new List<Response>();
        for (Request request : requests) responses.add(check(request));
        return responses;
    }

    static Response check(Request request) {
        Response response = new Response();
        if (request.factIds == null || request.factTexts == null || request.factIds.size() != request.factTexts.size()) {
            response.reason = 'the facts could not be read';
            return response;
        }
        Draft draft;
        try {
            Integer opens = request.reply.indexOf('{'), closes = request.reply.lastIndexOf('}');
            draft = (Draft) JSON.deserializeStrict(request.reply.substring(opens, closes + 1), Draft.class);
        } catch (Exception e) {
            response.reason = 'the reply was not in the expected format';
            return response;
        }
        if (draft.brief == null || draft.brief.isEmpty()) {
            response.reason = 'the brief was empty';
            return response;
        }
        Map<String, String> byId = new Map<String, String>();
        for (Integer i = 0; i < request.factIds.size(); i++) byId.put(request.factIds[i], request.factTexts[i]);

        for (Line line : draft.brief) {
            response.reason = problem(line, byId, false);
            if (response.reason != null) return response;
        }
        if (draft.call_topics != null) for (Line line : draft.call_topics) {
            response.reason = problem(line, byId, true);
            if (response.reason != null) return response;
        }
        response.passed = true;
        response.summary = render(draft.brief);
        response.topics = render(draft.call_topics);
        return response;
    }

    static String render(List<Line> lines) {
        List<String> shown = new List<String>();
        if (lines != null) for (Line line : lines) shown.add('- ' + line.text + ' [' + String.join(line.ids, ', ') + ']');
        return shown.isEmpty() ? null : String.join(shown, '\n');
    }

    static String problem(Line line, Map<String, String> byId, Boolean isTopic) {
        if (line == null || String.isBlank(line.text)) return 'a sentence was empty';
        if (line.ids == null || line.ids.isEmpty()) return 'a sentence had no citation';
        String cited = '';
        for (String id : line.ids) {
            if (!byId.containsKey(id)) return 'a sentence cited ' + id + ', which is not one of this patient\'s facts';
            cited += ' ' + String.valueOf(byId.get(id)).toLowerCase();
        }
        String text = line.text.toLowerCase();
        if (UNSAFE.matcher(text).find()) return 'a sentence held a link, markup or unusual digits';
        Set<Decimal> known = numbers(cited);
        for (Decimal n : numbers(text)) {
            if (!known.contains(n)) return 'a sentence gave the number ' + n.toPlainString() + ', which its cited facts do not contain';
        }
        if (isTopic && !QUESTION.matcher(text).find()) return 'a call topic was not a question';
        Set<String> citedWords = new Set<String>(cited.split('[^\\p{L}]+'));
        Boolean usesFact = isTopic;
        for (String word : text.split('[^\\p{L}]+')) {
            if (word == '' || (NEUTRAL.contains(word) && !citedWords.contains(word)) || (isTopic && QUESTION_WORDS.contains(word))) continue;
            if (citedWords.contains(word) || citedWords.contains(word + 's') || citedWords.contains(word.removeEnd('s'))) {
                if (word != '') usesFact = true;
                continue;
            }
            if (NUMBER_WORDS.containsKey(word) && known.contains(NUMBER_WORDS.get(word))) continue;
            Integer month = MONTHS.indexOf(word) + 1;
            if (month > 0 && cited.contains('-' + String.valueOf(month).leftPad(2, '0') + '-')) continue;
            if (word == 'percent' && cited.contains('%')) continue;
            return 'a sentence said "' + word + '", which its cited facts do not say';
        }
        if (!usesFact) return 'a sentence said nothing from its cited facts';
        return null;
    }

    static Set<Decimal> numbers(String text) {
        Set<Decimal> found = new Set<Decimal>();
        Matcher m = NUMBERS.matcher(text);
        while (m.find()) found.add(Decimal.valueOf(m.group()).stripTrailingZeros());
        return found;
    }
}
