package com.tbm.careerpathlearning.service;

import ch.qos.logback.classic.Logger;
import ch.qos.logback.classic.spi.ILoggingEvent;
import ch.qos.logback.core.read.ListAppender;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.node.ObjectNode;
import com.tbm.careerpathlearning.service.GeminiClient.AppraisalProviderException;
import com.tbm.careerpathlearning.service.appraisalinsight.AppraisalInsightTemplate;
import org.junit.jupiter.api.Test;
import org.slf4j.LoggerFactory;
import org.springframework.http.HttpStatus;
import org.springframework.test.util.ReflectionTestUtils;
import org.springframework.web.reactive.function.client.*;
import reactor.core.publisher.Mono;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import org.springframework.http.codec.HttpMessageWriter;
import org.springframework.http.server.reactive.ServerHttpRequest;
import org.springframework.mock.http.client.reactive.MockClientHttpRequest;
import org.springframework.web.reactive.function.BodyInserter;
import org.springframework.web.reactive.function.server.HandlerStrategies;
import static org.junit.jupiter.api.Assertions.*;

class GeminiClientAppraisalResponseTest {
    final ObjectMapper json = new ObjectMapper().findAndRegisterModules();
    final AtomicInteger requests = new AtomicInteger();
    ObjectNode envelope(String text) {
        var root = json.createObjectNode();
        root.putArray("candidates").addObject().put("finishReason", "STOP")
                .putObject("content").putArray("parts").addObject().put("text", text);
        return root;
    }
    GeminiClient client(ObjectNode reply) {
        var web = WebClient.builder().exchangeFunction(request -> {
            assertEquals("127.0.0.1", request.url().getHost());
            requests.incrementAndGet();
            return Mono.just(ClientResponse.create(HttpStatus.OK).header("Content-Type", "application/json")
                    .body(reply.toString()).build());
        }).build();
        var client = new GeminiClient(web);
        ReflectionTestUtils.setField(client, "apiKey", "private-key-fixture-not-real");
        ReflectionTestUtils.setField(client, "model", "gemini-3.5-flash-lite");
        ReflectionTestUtils.setField(client, "baseUrl", "http://127.0.0.1:9/v1beta");
        return client;
    }
    void assertSafeDiagnostic(ObjectNode reply, String reason) {
        var logger = (Logger) LoggerFactory.getLogger(org.slf4j.Logger.ROOT_LOGGER_NAME);
        var events = new ListAppender<ILoggingEvent>();
        events.start(); logger.addAppender(events);
        try {
            var failure = assertThrows(AppraisalProviderException.class,
                    () -> client(reply).generateAppraisalJson("private-prompt-fixture"));
            assertEquals("INVALID_RESPONSE", failure.code());
            assertEquals("AI insight could not be generated: INVALID_RESPONSE", failure.getMessage());
            var messages = events.list.stream().filter(e -> e.getFormattedMessage().startsWith("Appraisal insight response rejected:")).toList();
            assertEquals(1, messages.size());
            assertEquals("Appraisal insight response rejected: stage=EXTRACTION reason=" + reason, messages.get(0).getFormattedMessage());
            assertNull(messages.get(0).getThrowableProxy());
            assertTrue(events.list.stream().noneMatch(e -> e.getFormattedMessage().contains("private-")));
            assertEquals(1, requests.get(), "no provider retry");
        } finally { logger.detachAppender(events); events.stop(); }
    }
    @Test void emptyTextHasReasonOnlyDiagnostic() {
        assertSafeDiagnostic(envelope(""), "RESPONSE_TEXT_EMPTY");
    }
    @Test void oversizedTextHasReasonOnlyDiagnostic() {
        assertSafeDiagnostic(envelope("private-response-fixture ".repeat(1400)), "RESPONSE_TEXT_TOO_LARGE");
    }
    @Test void thoughtOnlyOutputHasEmptyTextDiagnostic() {
        var response = envelope("private-thought-fixture");
        ((ObjectNode) response.path("candidates").get(0).path("content").path("parts").get(0)).put("thought", true);
        assertSafeDiagnostic(response, "RESPONSE_TEXT_EMPTY");
    }
    @Test void validOutputIsUnchangedAndSentOnce() {
        assertEquals("{\"fixture\":true}", client(envelope("{\"fixture\":true}")).generateAppraisalJson("fictional"));
        assertEquals(1, requests.get());
    }
    @Test void incompleteFinishKeepsExistingErrorAndDoesNotRetry() {
        var response = envelope("{}");
        ((ObjectNode) response.path("candidates").get(0)).put("finishReason", "MAX_TOKENS");
        assertEquals("INCOMPLETE_RESPONSE", assertThrows(AppraisalProviderException.class,
                () -> client(response).generateAppraisalJson("fictional")).code());
        assertEquals(1, requests.get());
    }
    @Test void safeNegativeWordingPassesTheRealClientAndValidatorPipeline() throws Exception {
        var template = new AppraisalInsightTemplate(json);
        var evidence = template.evidence(AppraisalInsightTemplate.ScenarioId.LIMITED_EVIDENCE);
        var response = json.createObjectNode();
        for (String section : new String[]{"performanceSummary", "keyStrengths", "areasForImprovement", "performanceTrend", "informationGaps"}) {
            response.putArray(section).addObject().put("text", "The recorded evidence is limited.").putArray("evidenceIds").add("GAPS");
        }
        var result = template.validate(client(envelope(response.toString())).generateAppraisalJson(template.prompt(evidence)), evidence);
        assertTrue(result.appraisalConsiderations().promotionDiscussion().text().contains("promotion readiness is not established"));
        assertEquals(1, requests.get());
    }
    @Test void outboundStructuredSchemaMatchesTheFiveSectionProviderContract() throws Exception {
        var web = WebClient.builder().exchangeFunction(request -> {
            assertEquals("127.0.0.1", request.url().getHost());
            var body = new MockClientHttpRequest(request.method(), request.url());
            body.getHeaders().putAll(request.headers());
            return request.body().insert(body, new BodyInserter.Context() {
                public List<HttpMessageWriter<?>> messageWriters() { return HandlerStrategies.withDefaults().messageWriters(); }
                public Optional<ServerHttpRequest> serverRequest() { return Optional.empty(); }
                public Map<String, Object> hints() { return Map.of(); }
            }).then(Mono.defer(body::getBodyAsString)).onErrorMap(error -> new AssertionError("Offline schema capture failed", error)).map(text -> {
                try {
                    var schema = json.readTree(text).path("generationConfig").path("responseSchema");
                    assertEquals(json.valueToTree(List.of("performanceSummary", "keyStrengths", "areasForImprovement",
                            "performanceTrend", "informationGaps")), schema.get("required"));
                    assertFalse(schema.path("properties").has("appraisalConsiderations"));
                    assertEquals(5, schema.path("properties").size());
                } catch (java.io.IOException invalid) { throw new AssertionError(invalid); }
                return ClientResponse.create(HttpStatus.OK).header("Content-Type", "application/json")
                        .body(envelope("{}").toString()).build();
            });
        }).build();
        var client = new GeminiClient(web);
        ReflectionTestUtils.setField(client, "apiKey", "offline-test-key");
        ReflectionTestUtils.setField(client, "model", "gemini-3.5-flash-lite");
        ReflectionTestUtils.setField(client, "baseUrl", "http://127.0.0.1:9/v1beta");
        assertEquals("{}", client.generateAppraisalJson("fictional"));
    }
}
