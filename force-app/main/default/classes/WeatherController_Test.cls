@isTest
private class WeatherController_Test {

    // Mock de respuesta HTTP: simula lo que devolvería OpenWeatherMap
    private class WeatherMock implements HttpCalloutMock {
        public HTTPResponse respond(HTTPRequest req) {
            HttpResponse res = new HttpResponse();
            res.setHeader('Content-Type', 'application/json');
            res.setStatusCode(200);
            res.setBody('{'
                + '"name": "Buenos Aires",'
                + '"main": {"temp": 22.5, "feels_like": 21.0, "humidity": 60, "temp_min": 18.0, "temp_max": 25.0},'
                + '"weather": [{"description": "cielo despejado", "icon": "01d"}],'
                + '"wind": {"speed": 3.5}'
                + '}');
            return res;
        }
    }

    // Mock que simula un error de la API
    private class WeatherMockError implements HttpCalloutMock {
        public HTTPResponse respond(HTTPRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(404);
            res.setStatus('Not Found');
            return res;
        }
    }

    @TestSetup
    static void setupData() {
        // Crear contacto de prueba con dirección
        Contact c = new Contact(
            FirstName = 'Test',
            LastName   = 'Weather',
            MailingCity    = 'Buenos Aires',
            MailingCountry = 'Argentina'
        );
        insert c;
    }

    @isTest
    static void testGetWeatherSuccess() {
        Contact c = [SELECT Id FROM Contact WHERE LastName = 'Weather' LIMIT 1];

        Test.setMock(HttpCalloutMock.class, new WeatherMock());

        Test.startTest();
        Map<String, Object> result = WeatherController.getWeatherByContactId(c.Id);
        Test.stopTest();

        // Verificar que los datos llegan correctamente
        System.assertNotEquals(null, result, 'El resultado no debe ser null');
        System.assertEquals('Buenos Aires', result.get('cityName'), 'Ciudad incorrecta');
        System.assertEquals(22.5, result.get('temperature'), 'Temperatura incorrecta');
        System.assertEquals('cielo despejado', result.get('description'), 'Descripción incorrecta');
    }

    @isTest
    static void testGetWeatherApiError() {
        Contact c = [SELECT Id FROM Contact WHERE LastName = 'Weather' LIMIT 1];

        Test.setMock(HttpCalloutMock.class, new WeatherMockError());

        Test.startTest();
        try {
            WeatherController.getWeatherByContactId(c.Id);
            System.assert(false, 'Debería haber lanzado excepción');
        } catch (AuraHandledException e) {
            System.assert(e.getMessage() != null, 'La excepción debe tener mensaje');
        }
        Test.stopTest();
    }

    @isTest
    static void testContactWithoutAddress() {
        // Contacto sin dirección
        Contact c = new Contact(FirstName = 'Sin', LastName = 'Direccion');
        insert c;

        Test.startTest();
        try {
            WeatherController.getWeatherByContactId(c.Id);
            System.assert(false, 'Debería haber lanzado excepción por dirección vacía');
        } catch (AuraHandledException e) {
            System.assert(e.getMessage().contains('dirección'), 'Mensaje de error inesperado');
        }
        Test.stopTest();
    }
}
