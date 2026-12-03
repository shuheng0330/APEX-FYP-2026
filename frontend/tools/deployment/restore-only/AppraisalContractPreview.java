import com.fasterxml.jackson.databind.*;
import com.tbm.careerpathlearning.dto.AppraisalInsightDto.Evidence;
import com.tbm.careerpathlearning.service.appraisalinsight.AppraisalInsightTemplate;
import com.tbm.careerpathlearning.service.appraisalinsight.AppraisalInsightContract;
import java.nio.file.*;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.*;

/** Typed native-capture round trip, checked against the actual packaged runtime template output. */
class AppraisalContractPreview {
    record Capture(boolean verified, int providerCalls, boolean applicationGenerationEnabled,
            String fingerprint, boolean excludedJanuary2020, Evidence evidence, JsonNode sourceReferences) {}
    record Frame(String instructions, String evidence) {}
    static Frame frame(String prompt) {
        String begin="BEGIN UNTRUSTED FICTIONAL EVIDENCE JSON\n";
        String end="\nEND UNTRUSTED FICTIONAL EVIDENCE JSON";
        int start=prompt.indexOf(begin);
        if(start<0 || start!=prompt.lastIndexOf(begin) || !prompt.endsWith(end))
            throw new IllegalStateException("Unexpected prompt framing");
        return new Frame(prompt.substring(0,start),prompt.substring(start+begin.length(),prompt.length()-end.length()));
    }
    static boolean sameEvidence(JsonNode a,JsonNode b) {
        if(a==null || b==null) return a==b;
        if(a.isNumber() && b.isNumber()) return a.decimalValue().compareTo(b.decimalValue())==0;
        if(a.isObject() && b.isObject()) {
            if(a.size()!=b.size()) return false;
            var names=a.fieldNames();
            while(names.hasNext()){String name=names.next();if(!sameEvidence(a.get(name),b.get(name)))return false;}
            return true;
        }
        if(a.isArray() && b.isArray()) {
            if(a.size()!=b.size()) return false;
            for(int i=0;i<a.size();i++)if(!sameEvidence(a.get(i),b.get(i)))return false;
            return true;
        }
        return a.equals(b);
    }
    static String sha(byte[] bytes)throws Exception {
        return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(bytes));
    }
    public static void main(String[] args) throws Exception {
        if(args.length!=5) throw new IllegalArgumentException("Native capture, output, oracle, approved prompt and fingerprint required");
        var json = new ObjectMapper().findAndRegisterModules().disable(SerializationFeature.WRITE_DATES_AS_TIMESTAMPS);
        var source = Path.of(args[0]);
        var directory = Path.of(args[1]);
        // Bind directly from JSON tokens. readTree/treeToValue can discard BigDecimal scale.
        var document = json.readValue(source.toFile(),Capture.class);
        if (!document.verified() || !document.excludedJanuary2020() || document.providerCalls()!=0
                || document.applicationGenerationEnabled() || !args[4].equals(document.fingerprint()))
            throw new IllegalStateException("Approved fictional evidence qualification missing");
        var evidence = document.evidence();
        if (evidence.startDate().getYear()!=2019 || evidence.history().size()!=2
                || evidence.history().get(0).startDate().getYear()!=2017 || evidence.history().get(1).startDate().getYear()!=2018
                || evidence.history().stream().anyMatch(h -> !h.comparable()))
            throw new IllegalStateException("Wrong period/history");
        var template = new AppraisalInsightTemplate(json);
        String prompt = template.prompt(evidence);
        byte[] bytes=prompt.getBytes(StandardCharsets.UTF_8);
        byte[] oracle=Files.readAllBytes(Path.of(args[2]));
        if(!Arrays.equals(bytes,oracle)) throw new IllegalStateException("Preview/runtime byte mismatch; no preview published");
        var actual=frame(prompt);
        var approved=frame(Files.readString(Path.of(args[3])));
        if(!actual.instructions().equals(approved.instructions())
                || !sameEvidence(json.readTree(actual.evidence()),json.readTree(approved.evidence())))
            throw new IllegalStateException("Instructions or approved fictional evidence changed");
        var schema=AppraisalInsightContract.responseSchema();
        var fields=List.of("performanceSummary","keyStrengths","areasForImprovement","performanceTrend","informationGaps");
        if(!fields.equals(schema.get("required")) || !"appraisal-v2".equals(AppraisalInsightTemplate.VERSION))
            throw new IllegalStateException("Unreviewed provider contract");
        Files.write(directory.resolve("provider-preview.txt"),bytes,StandardOpenOption.CREATE_NEW);
        var request=Map.of("contents",List.of(Map.of("parts",List.of(Map.of("text",prompt)))),
                "generationConfig",Map.of("temperature",0.2,"maxOutputTokens",4096,"responseMimeType","application/json","responseSchema",schema));
        Files.writeString(directory.resolve("request-envelope.json"),json.writeValueAsString(request),StandardOpenOption.CREATE_NEW);
        var report = new LinkedHashMap<String,Object>();
        report.put("toolingVersion","native-typed-preview/1");
        report.put("templateVersion", AppraisalInsightTemplate.VERSION);
        report.put("promptSha256",sha(bytes));
        report.put("runtimeOracleSha256",sha(oracle));
        report.put("byteForByteEqual",true);
        report.put("bytes",bytes.length);
        report.put("approvedInstructionsUnchanged",true);
        report.put("approvedEvidenceValuesUnchanged",true);
        report.put("providerSections",fields);
        report.put("evidenceFingerprint", document.fingerprint());
        report.put("currentScores", evidence.scores());
        report.put("historicalYears", evidence.history().stream().map(h -> h.startDate().getYear()).toList());
        report.put("january2020Excluded", true);
        report.put("providerCalls", 0);
        report.put("approvalRequiredBeforeGeneration", true);
        json.writerWithDefaultPrettyPrinter().writeValue(directory.resolve("preview.json").toFile(), report);
        System.out.println("Exact packaged prompt preview verified against native runtime output; no provider call.");
    }
}
