package com.incoda.leydenwithquarkus.domain.model;

public record FraudRuleMatch(
        String ruleCode,
        String ruleName,
        Severity severity,
        String description) {
}
