@isTest
private class AccountWeatherController_Test {

    // ---- Mocks HTTP -------------------------------------------------------

    /** Respuesta con condición NORMAL (viento 15 km/h, lluvia 20%) */
    private class MockNormal implements HttpCalloutMock {
        public HTTPResponse respond(HTTPRequest req) {
            HttpResponse res = new HttpResponse();
            res.setHeader('Content-Type', 'application/json');
            res.setStatusCode(200);
            res.setBody('{"timelines":{"daily":[{"time":"2026-06-10T06:00:00Z","values":{'
                + '"windSpeedAvg":15.0,'
                + '"precipitationProbabilityAvg":20.0,'
                + '"temperatureAvg":22.5}}]}}');
            return res;
        }
    }

    /** Respuesta con condición ADVERSA (viento 75 km/h, lluvia 80%) */
    private class MockAdverso implements HttpCalloutMock {
        public HTTPResponse respond(HTTPRequest req) {
            HttpResponse res = new HttpResponse();
            res.setHeader('Content-Type', 'application/json');
            res.setStatusCode(200);
            res.setBody('{"timelines":{"daily":[{"time":"2026-06-10T06:00:00Z","values":{'
                + '"windSpeedAvg":75.0,'
                + '"precipitationProbabilityAvg":80.0,'
                + '"temperatureAvg":10.0}}]}}');
            return res;
        }
    }

    /** Error HTTP 500 de Tomorrow.io */
    private class MockError implements HttpCalloutMock {
        public HTTPResponse respond(HTTPRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(500);
            res.setBody('{"error":"Internal Server Error"}');
            return res;
        }
    }

    // ---- Tests ------------------------------------------------------------

    @isTest
    static void testGetWeatherByCoordinates_Normal() {
        Test.setMock(HttpCalloutMock.class, new MockNormal());

        Test.startTest();
        Map<String, Object> result = AccountWeatherController.getWeatherByCoordinates(
            -31.42, -64.18, '2026-06-10'
        );
        Test.stopTest();

        System.assertNotEquals(null, result, 'El resultado no debe ser nulo');
        System.assertEquals(false, result.get('esAdverso'), 'Condición normal: esAdverso debe ser false');
        System.assertEquals(22.5, result.get('temperatura'), 'Temperatura debe ser 22.5');
    }

    @isTest
    static void testGetWeatherByCoordinates_Adverso() {
        Test.setMock(HttpCalloutMock.class, new MockAdverso());

        Test.startTest();
        Map<String, Object> result = AccountWeatherController.getWeatherByCoordinates(
            -31.42, -64.18, '2026-06-10'
        );
        Test.stopTest();

        System.assertEquals(true, result.get('esAdverso'), 'Condición adversa: esAdverso debe ser true');
        System.assertNotEquals('', result.get('motivo'), 'El motivo no debe estar vacío');
    }

    @isTest
    static void testGetWeatherByCoordinates_NullLat() {
        Test.startTest();
        try {
            AccountWeatherController.getWeatherByCoordinates(null, -64.18, '2026-06-10');
            System.assert(false, 'Debería haber lanzado AuraHandledException');
        } catch (AuraHandledException e) {
            System.assert(e.getMessage() != null, 'El mensaje de error no debe ser nulo');
        }
        Test.stopTest();
    }

    @isTest
    static void testGetWeatherByCoordinates_NullLng() {
        Test.startTest();
        try {
            AccountWeatherController.getWeatherByCoordinates(-31.42, null, '2026-06-10');
            System.assert(false, 'Debería haber lanzado AuraHandledException');
        } catch (AuraHandledException e) {
            System.assert(e.getMessage() != null, 'El mensaje de error no debe ser nulo');
        }
        Test.stopTest();
    }

    @isTest
    static void testGetWeatherByCoordinates_FechaInvalida() {
        Test.startTest();
        try {
            AccountWeatherController.getWeatherByCoordinates(-31.42, -64.18, 'fecha-invalida');
            System.assert(false, 'Debería haber lanzado AuraHandledException');
        } catch (AuraHandledException e) {
            System.assert(e.getMessage() != null, 'El mensaje de error no debe ser nulo');
        }
        Test.stopTest();
    }

    @isTest
    static void testGetWeatherByCoordinates_ErrorHttp() {
        Test.setMock(HttpCalloutMock.class, new MockError());

        Test.startTest();
        try {
            AccountWeatherController.getWeatherByCoordinates(-31.42, -64.18, '2026-06-10');
            System.assert(false, 'Debería haber lanzado AuraHandledException');
        } catch (AuraHandledException e) {
            System.assert(e.getMessage() != null, 'El mensaje de error no debe ser nulo');
        }
        Test.stopTest();
    }
}
