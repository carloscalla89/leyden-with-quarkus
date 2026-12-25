package com.incoda.leydenwithquarkus.infrastructure.filter;

import jakarta.ws.rs.client.ClientRequestContext;
import jakarta.ws.rs.client.ClientRequestFilter;
import jakarta.ws.rs.client.ClientResponseContext;
import jakarta.ws.rs.client.ClientResponseFilter;
import jakarta.ws.rs.ext.Provider;
import lombok.extern.slf4j.Slf4j;

/**
 * Filtro de entrada y salida de las llamadas a servicios externos hechas con un
 * REST client. Registra la llamada y su duración.
 * <p>
 * No agrega el header {@code traceparent}: de eso se encarga OpenTelemetry, que
 * instrumenta el cliente y crea un span hijo de la petición en curso.
 */
@Provider
@Slf4j
public class RestClientLoggingFilter implements ClientRequestFilter, ClientResponseFilter {

    private static final String START_NANOS_PROPERTY = "trace.restClientStartNanos";

    @Override
    public void filter(ClientRequestContext requestContext) {
        requestContext.setProperty(START_NANOS_PROPERTY, System.nanoTime());
        log.info("[REST CLIENT] - REQUEST: method={} uri={}", requestContext.getMethod(), requestContext.getUri());
    }

    @Override
    public void filter(ClientRequestContext requestContext, ClientResponseContext responseContext) {
        int status = responseContext.getStatus();
        long durationMs = durationMs(requestContext);
        // status 0 significa que no hubo respuesta (por ejemplo, timeout).
        if (status >= 200 && status < 400) {
            log.info("[REST CLIENT] - RESPONSE statusCode={} duration={}ms", status, durationMs);
        } else {
            log.error("[REST CLIENT] - RESPONSE statusCode={} duration={}ms", status, durationMs);
        }
    }

    private static long durationMs(ClientRequestContext requestContext) {
        Object start = requestContext.getProperty(START_NANOS_PROPERTY);
        if (!(start instanceof Long startNanos)) {
            return 0L;
        }
        return (System.nanoTime() - startNanos) / 1_000_000;
    }
}
