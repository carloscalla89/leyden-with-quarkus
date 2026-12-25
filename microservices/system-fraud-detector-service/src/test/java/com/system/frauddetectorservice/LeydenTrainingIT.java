package com.system.frauddetectorservice;

import static io.restassured.RestAssured.given;
import static org.hamcrest.Matchers.equalTo;
import static org.hamcrest.Matchers.notNullValue;

import org.junit.jupiter.api.Test;

import io.quarkus.test.junit.QuarkusIntegrationTest;

// Integration tests que sirven de "training run" para el AOT cache de Project Leyden
// (se ejecutan en el build con -Dquarkus.package.jar.aot.enabled=true -DskipITs=false).
// Solo tocan endpoints que no abren conexion a la BD: el build no tiene acceso a Neon.
@QuarkusIntegrationTest
public class LeydenTrainingIT {

    private static final String TRACEPARENT =
            "00-12345678901234567890123456789012-1234567890123456-01";

    // RestAssured ya antepone el root-path (/api/v1/system/fraud-detector-service).
    // Los endpoints no-application (health) se llaman por su ruta absoluta.

    @Test
    void healthLiveShouldBeUp() {
        given()
                .header("traceparent", TRACEPARENT)
        .when()
                .get("/q/health/live")
        .then()
                .statusCode(200)
                .body("status", equalTo("UP"));
    }

    @Test
    void evaluateInvalidTransactionShouldReturnBadRequest() {
        given()
                .header("traceparent", TRACEPARENT)
                .contentType("application/json")
                .body("""
                        {
                          "eventType": "TRANSACTION_AUTHORIZED",
                          "transactionType": "TRANSFER"
                        }
                        """)
        .when()
                .post("/transactions/evaluate")
        .then()
                .statusCode(400)
                .body("status", equalTo(400))
                .body("errors", notNullValue());
    }

    @Test
    void listAlertsWithInvalidPaginationShouldReturnBadRequest() {
        given()
                .header("traceparent", TRACEPARENT)
                .queryParam("page", 0)
        .when()
                .get("/alerts")
        .then()
                .statusCode(400)
                .body("status", equalTo(400));
    }

    @Test
    void getAlertWithInvalidUuidShouldReturnBadRequest() {
        given()
                .header("traceparent", TRACEPARENT)
        .when()
                .get("/alerts/not-a-uuid")
        .then()
                .statusCode(400)
                .body("status", equalTo(400));
    }
}
