package com.incoda.leydenwithquarkus.domain.service;

import com.system.frauddetectorservice.domain.model.FraudRuleMatch;
import com.system.frauddetectorservice.domain.model.TransactionEvent;

import java.util.Optional;

// Contrato de una regla de fraude: agregar una regla nueva no toca el caso de uso.
public interface FraudRule {

    String code();

    Optional<FraudRuleMatch> evaluate(TransactionEvent event);
}
