package com.incoda.leydenwithquarkus.domain.dto;

import io.quarkus.runtime.annotations.RegisterForReflection;

import java.util.List;
import java.util.UUID;

// Contrato del POST /transactions/evaluate: devuelve el contexto del evento evaluado
// (eventId/transactionId) junto con las alertas creadas, así el cliente siempre ve
// qué transacción se procesó, incluso cuando no disparó ninguna regla (alerts vacío).
@RegisterForReflection
public record TransactionEvaluationResponseDto(
        UUID eventId,
        UUID transactionId,
        List<EvaluatedAlertDto> alerts) {
}
