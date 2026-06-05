/**
 * @description Pruebas unitarias para GeocodeService.
 *              Cubre los escenarios principales del método obtenerCoordenadas
 *              y los métodos de soporte privados.
 *
 *              Todos los callouts HTTP son interceptados por mocks, por lo que
 *              estas pruebas NO realizan llamadas reales a Google Geocoding API.
 *
 * @author      Desarrollo Salesforce
 * @date        2026-06-04
 */
@isTest
private class GeocodeService_Test {

    // ============================================================
    // Mocks de HTTP
    // ============================================================

    /**
     * @description Mock que simula una respuesta exitosa de Google Geocoding API.
     *              Retorna las coordenadas de Córdoba, Argentina.
     */
    private class MockGeocodeExitoso implements HttpCalloutMock {
        public HTTPResponse respond(HTTPRequest req) {
            HttpResponse res = new HttpResponse();
            res.setHeader('Content-Type', 'application/json');
            res.setStatusCode(200);
            res.setBody('{'
                + '"status": "OK",'
                + '"results": [{'
                + '  "geometry": {'
                + '    "location": {'
                + '      "lat": -31.4201,'
                + '      "lng": -64.1888'
                + '    }'
                + '  }'
                + '}]'
                + '}');
            return res;
        }
    }

    /**
     * @description Mock que simula una respuesta de Google con estado ZERO_RESULTS.
     *              Ocurre cuando la dirección no pudo ser encontrada en el mapa.
     */
    private class MockGeocodeZeroResults implements HttpCalloutMock {
        public HTTPResponse respond(HTTPRequest req) {
            HttpResponse res = new HttpResponse();
            res.setHeader('Content-Type', 'application/json');
            res.setStatusCode(200);
            res.setBody('{'
                + '"status": "ZERO_RESULTS",'
                + '"results": []'
                + '}');
            return res;
        }
    }

    /**
     * @description Mock que simula una respuesta de Google con estado REQUEST_DENIED.
     *              Ocurre cuando la API Key es inválida o no tiene permisos.
     */
    private class MockGeocodeRequestDenied implements HttpCalloutMock {
        public HTTPResponse respond(HTTPRequest req) {
            HttpResponse res = new HttpResponse();
            res.setHeader('Content-Type', 'application/json');
            res.setStatusCode(200);
            res.setBody('{'
                + '"status": "REQUEST_DENIED",'
                + '"error_message": "The provided API key is invalid.",'
                + '"results": []'
                + '}');
            return res;
        }
    }

    /**
     * @description Mock que simula un error HTTP 500 del servidor de Google.
     *              Representa un fallo en la infraestructura del servicio externo.
     */
    private class MockGeocodeErrorHttp implements HttpCalloutMock {
        public HTTPResponse respond(HTTPRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(500);
            res.setStatus('Internal Server Error');
            return res;
        }
    }

    // ============================================================
    // Tests de obtenerCoordenadas
    // ============================================================

    /**
     * @description Escenario feliz: la dirección es válida y Google retorna coordenadas.
     *              Verifica que el mapa de retorno contenga latitud y longitud correctas.
     */
    @isTest
    static void testObtenerCoordenadas_Exitoso() {
        Test.setMock(HttpCalloutMock.class, new MockGeocodeExitoso());

        Test.startTest();
        Map<String, Decimal> coordenadas = GeocodeService.obtenerCoordenadas(
            'Av. Hipólito Yrigoyen 455, Córdoba, Argentina'
        );
        Test.stopTest();

        // Verificar que el mapa no sea nulo y tenga las claves esperadas
        System.assertNotEquals(null, coordenadas, 'El resultado no debería ser nulo');
        System.assert(coordenadas.containsKey('latitud'),  'Debe contener la clave latitud');
        System.assert(coordenadas.containsKey('longitud'), 'Debe contener la clave longitud');

        // Verificar los valores exactos retornados por el mock
        System.assertEquals(-31.4201, coordenadas.get('latitud'),
            'La latitud no coincide con el valor esperado');
        System.assertEquals(-64.1888, coordenadas.get('longitud'),
            'La longitud no coincide con el valor esperado');
    }

    /**
     * @description Verifica que se lance GeocodeException al pasar una dirección vacía.
     *              No debe realizarse ningún callout HTTP en este caso.
     */
    @isTest
    static void testObtenerCoordenadas_DireccionVacia() {
        Test.startTest();
        try {
            GeocodeService.obtenerCoordenadas('');
            System.assert(false, 'Debería haber lanzado GeocodeException');
        } catch (GeocodeService.GeocodeException ex) {
            System.assert(ex.getMessage().contains('no puede estar vacía'),
                'El mensaje de error debería indicar que la dirección está vacía');
        }
        Test.stopTest();
    }

    /**
     * @description Verifica que se lance GeocodeException al pasar una dirección nula.
     */
    @isTest
    static void testObtenerCoordenadas_DireccionNula() {
        Test.startTest();
        try {
            GeocodeService.obtenerCoordenadas(null);
            System.assert(false, 'Debería haber lanzado GeocodeException');
        } catch (GeocodeService.GeocodeException ex) {
            System.assert(ex.getMessage() != null, 'Debe haber un mensaje de error');
        }
        Test.stopTest();
    }

    /**
     * @description Verifica que se lance GeocodeException cuando Google retorna
     *              ZERO_RESULTS (dirección no encontrada en el mapa).
     */
    @isTest
    static void testObtenerCoordenadas_ZeroResults() {
        Test.setMock(HttpCalloutMock.class, new MockGeocodeZeroResults());

        Test.startTest();
        try {
            GeocodeService.obtenerCoordenadas('Dirección Inexistente XYZ 99999');
            System.assert(false, 'Debería haber lanzado GeocodeException');
        } catch (GeocodeService.GeocodeException ex) {
            System.assert(ex.getMessage().contains('ZERO_RESULTS'),
                'El mensaje debe mencionar el estado ZERO_RESULTS de Google');
        }
        Test.stopTest();
    }

    /**
     * @description Verifica que se lance GeocodeException cuando Google retorna
     *              REQUEST_DENIED (API Key inválida o sin permisos).
     */
    @isTest
    static void testObtenerCoordenadas_RequestDenied() {
        Test.setMock(HttpCalloutMock.class, new MockGeocodeRequestDenied());

        Test.startTest();
        try {
            GeocodeService.obtenerCoordenadas('Córdoba, Argentina');
            System.assert(false, 'Debería haber lanzado GeocodeException');
        } catch (GeocodeService.GeocodeException ex) {
            System.assert(ex.getMessage().contains('REQUEST_DENIED'),
                'El mensaje debe mencionar el estado REQUEST_DENIED de Google');
        }
        Test.stopTest();
    }

    /**
     * @description Verifica que se lance GeocodeException cuando el servidor
     *              retorna un código HTTP de error (500).
     */
    @isTest
    static void testObtenerCoordenadas_ErrorHttp500() {
        Test.setMock(HttpCalloutMock.class, new MockGeocodeErrorHttp());

        Test.startTest();
        try {
            GeocodeService.obtenerCoordenadas('Buenos Aires, Argentina');
            System.assert(false, 'Debería haber lanzado GeocodeException');
        } catch (GeocodeService.GeocodeException ex) {
            System.assert(ex.getMessage().contains('500'),
                'El mensaje de error debe mencionar el código HTTP 500');
        }
        Test.stopTest();
    }

    /**
     * @description Verifica que el método parsearRespuesta del mock exitoso
     *              retorna exactamente dos entradas en el mapa (latitud y longitud).
     */
    @isTest
    static void testObtenerCoordenadas_MapaTieneDosCoordenadas() {
        Test.setMock(HttpCalloutMock.class, new MockGeocodeExitoso());

        Test.startTest();
        Map<String, Decimal> coordenadas = GeocodeService.obtenerCoordenadas(
            'Mendoza, Argentina'
        );
        Test.stopTest();

        System.assertEquals(2, coordenadas.size(),
            'El mapa de coordenadas debe tener exactamente 2 entradas: latitud y longitud');
    }
}
