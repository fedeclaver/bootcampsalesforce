/**
 * @description Pruebas unitarias para WeatherService.
 *              Cubre todos los escenarios del método obtenerPronostico:
 *              condiciones normales, condiciones adversas (viento / lluvia / ambas),
 *              errores de entrada, errores HTTP y fecha no encontrada en el forecast.
 *
 *              Como WeatherService llama internamente a GeocodeService (Google API)
 *              y luego a Tomorrow.io, se utiliza un mock multi-callout que discrimina
 *              la respuesta según la URL del endpoint.
 *
 *              Todos los callouts son simulados — no se realizan llamadas reales.
 *
 * @author      Desarrollo Salesforce
 * @date        2026-06-04
 */
@isTest
private class WeatherService_Test {

    // ============================================================
    // Constantes reutilizables en los tests
    // ============================================================

    /** Dirección de prueba usada en la mayoría de los tests */
    private static final String DIRECCION_PRUEBA = 'Av. Hipólito Yrigoyen 455, Córdoba, Argentina';

    /** Fecha de instalación de prueba: 6 de junio de 2026 */
    private static final Date FECHA_PRUEBA = Date.newInstance(2026, 6, 6);

    /** Respuesta exitosa de Google Geocoding API (Córdoba, Argentina) */
    private static final String BODY_GOOGLE_OK =
        '{"status":"OK","results":[{"geometry":{"location":{"lat":-31.4201,"lng":-64.1888}}}]}';

    // ============================================================
    // Clase base de mock multi-callout
    // ============================================================

    /**
     * @description Mock base que maneja la secuencia de dos callouts:
     *                1. Google Geocoding API → retorna coordenadas de Córdoba
     *                2. Tomorrow.io API     → retorna el body de clima configurado
     *
     *              Discrimina la respuesta usando la URL del endpoint para que
     *              cada servicio reciba su respuesta correspondiente.
     */
    private class MockMultiCallout implements HttpCalloutMock {

        // Body JSON que se retornará para la llamada a Tomorrow.io
        private String bodyTomorrowIO;
        // Código HTTP a retornar para la llamada a Tomorrow.io
        private Integer statusCodeTomorrowIO;

        /**
         * @param bodyTomorrow     Respuesta JSON de Tomorrow.io a simular.
         * @param statusCode       Código HTTP para Tomorrow.io (200 = éxito).
         */
        MockMultiCallout(String bodyTomorrow, Integer statusCode) {
            this.bodyTomorrowIO       = bodyTomorrow;
            this.statusCodeTomorrowIO = statusCode;
        }

        public HTTPResponse respond(HTTPRequest req) {
            HttpResponse res = new HttpResponse();
            res.setHeader('Content-Type', 'application/json');

            if (req.getEndpoint().contains('googleapis.com')) {
                // Primera llamada: Google Geocoding → siempre exitosa en los tests de WeatherService
                res.setStatusCode(200);
                res.setBody(BODY_GOOGLE_OK);

            } else if (req.getEndpoint().contains('tomorrow.io')) {
                // Segunda llamada: Tomorrow.io → varía según el escenario a testear
                res.setStatusCode(this.statusCodeTomorrowIO);
                res.setBody(this.bodyTomorrowIO);
            }

            return res;
        }
    }

    /**
     * @description Mock especial: Google falla con HTTP 500.
     *              Se usa para testear el manejo de error en la etapa de geocodificación.
     */
    private class MockGoogleFalla implements HttpCalloutMock {
        public HTTPResponse respond(HTTPRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(500);
            res.setStatus('Internal Server Error');
            return res;
        }
    }

    // ============================================================
    // Helpers: generadores de body JSON para Tomorrow.io
    // ============================================================

    /**
     * @description Genera el body JSON de Tomorrow.io para la fecha 2026-06-06
     *              con valores configurables de viento y precipitación.
     *
     * @param  viento         Velocidad del viento en km/h (windSpeedAvg)
     * @param  precipitacion  Probabilidad de lluvia en % (precipitationProbabilityAvg)
     * @param  temperatura    Temperatura en °C (temperatureAvg)
     */
    private static String generarBodyTomorrow(Decimal viento, Decimal precipitacion, Decimal temperatura) {
        return '{'
            + '"timelines":{'
            + '  "daily":[{'
            + '    "time":"2026-06-06T06:00:00Z",'
            + '    "values":{'
            + '      "windSpeedAvg":' + viento + ','
            + '      "precipitationProbabilityAvg":' + precipitacion + ','
            + '      "temperatureAvg":' + temperatura
            + '    }'
            + '  }]'
            + '}'
            + '}';
    }

    /**
     * @description Genera un body de Tomorrow.io con una fecha diferente a FECHA_PRUEBA,
     *              para simular el escenario en que el forecast no cubre la fecha solicitada.
     */
    private static String generarBodyTomorrowFechaDistinta() {
        return '{'
            + '"timelines":{'
            + '  "daily":[{'
            + '    "time":"2026-06-01T06:00:00Z",'
            + '    "values":{'
            + '      "windSpeedAvg":20.0,'
            + '      "precipitationProbabilityAvg":30,'
            + '      "temperatureAvg":18.0'
            + '    }'
            + '  }]'
            + '}'
            + '}';
    }

    // ============================================================
    // Tests: escenarios de condiciones normales (no adversas)
    // ============================================================

    /**
     * @description Escenario feliz: viento y precipitación dentro de los límites.
     *              Verifica que esAdverso sea false y motivo esté vacío.
     */
    @isTest
    static void testObtenerPronostico_CondicionesNormales() {
        // Viento 20 km/h (límite 40), precipitación 30% (límite 70%) → no adverso
        String bodyTomorrow = generarBodyTomorrow(20.0, 30, 15.8);
        Test.setMock(HttpCalloutMock.class, new MockMultiCallout(bodyTomorrow, 200));

        Test.startTest();
        Map<String, Object> resultado = WeatherService.obtenerPronostico(DIRECCION_PRUEBA, FECHA_PRUEBA);
        Test.stopTest();

        System.assertNotEquals(null, resultado, 'El resultado no debe ser nulo');
        System.assertEquals(false, (Boolean) resultado.get('esAdverso'),
            'No debe ser condición adversa con viento 20 km/h y lluvia 30%');
        System.assertEquals('', (String) resultado.get('motivo'),
            'El motivo debe estar vacío cuando no hay condición adversa');
        System.assertEquals(20.0,  (Decimal) resultado.get('velocidadViento'), 'Viento debe ser 20.0');
        System.assertEquals(30.0,  (Decimal) resultado.get('precipitacion'),   'Precipitación debe ser 30');
        System.assertEquals(15.8,  (Decimal) resultado.get('temperatura'),     'Temperatura debe ser 15.8');
    }

    /**
     * @description Verifica que el resultado contenga exactamente las 5 claves esperadas.
     */
    @isTest
    static void testObtenerPronostico_EstructuraDeRetorno() {
        String bodyTomorrow = generarBodyTomorrow(10.0, 20, 22.0);
        Test.setMock(HttpCalloutMock.class, new MockMultiCallout(bodyTomorrow, 200));

        Test.startTest();
        Map<String, Object> resultado = WeatherService.obtenerPronostico(DIRECCION_PRUEBA, FECHA_PRUEBA);
        Test.stopTest();

        // Verificar que el mapa tenga exactamente las 5 claves del contrato de la API
        System.assert(resultado.containsKey('esAdverso'),       'Falta clave esAdverso');
        System.assert(resultado.containsKey('motivo'),          'Falta clave motivo');
        System.assert(resultado.containsKey('velocidadViento'), 'Falta clave velocidadViento');
        System.assert(resultado.containsKey('precipitacion'),   'Falta clave precipitacion');
        System.assert(resultado.containsKey('temperatura'),     'Falta clave temperatura');
        System.assertEquals(5, resultado.size(), 'El resultado debe tener exactamente 5 claves');
    }

    // ============================================================
    // Tests: escenarios de condiciones adversas
    // ============================================================

    /**
     * @description Verifica que esAdverso sea true cuando el viento supera 40 km/h.
     *              La precipitación está dentro del límite, pero el viento no.
     */
    @isTest
    static void testObtenerPronostico_VientoAdverso() {
        // Viento 48.2 km/h (supera el límite de 40) → adverso por viento
        String bodyTomorrow = generarBodyTomorrow(48.2, 30, 15.8);
        Test.setMock(HttpCalloutMock.class, new MockMultiCallout(bodyTomorrow, 200));

        Test.startTest();
        Map<String, Object> resultado = WeatherService.obtenerPronostico(DIRECCION_PRUEBA, FECHA_PRUEBA);
        Test.stopTest();

        System.assertEquals(true, (Boolean) resultado.get('esAdverso'),
            'Debe ser adverso con viento de 48.2 km/h');
        System.assert(((String) resultado.get('motivo')).contains('Viento'),
            'El motivo debe mencionar el viento excesivo');
        System.assert(((String) resultado.get('motivo')).contains('48.2'),
            'El motivo debe incluir el valor del viento');
    }

    /**
     * @description Verifica que esAdverso sea true cuando la precipitación supera el 70%.
     *              El viento está dentro del límite, pero la precipitación no.
     */
    @isTest
    static void testObtenerPronostico_PrecipitacionAdversa() {
        // Precipitación 78% (supera el límite de 70%) → adverso por lluvia
        String bodyTomorrow = generarBodyTomorrow(20.0, 78, 15.8);
        Test.setMock(HttpCalloutMock.class, new MockMultiCallout(bodyTomorrow, 200));

        Test.startTest();
        Map<String, Object> resultado = WeatherService.obtenerPronostico(DIRECCION_PRUEBA, FECHA_PRUEBA);
        Test.stopTest();

        System.assertEquals(true, (Boolean) resultado.get('esAdverso'),
            'Debe ser adverso con precipitación de 78%');
        System.assert(((String) resultado.get('motivo')).contains('lluvia'),
            'El motivo debe mencionar la probabilidad de lluvia');
        System.assert(((String) resultado.get('motivo')).contains('78'),
            'El motivo debe incluir el valor de precipitación');
    }

    /**
     * @description Verifica que esAdverso sea true y el motivo contenga AMBOS problemas
     *              cuando tanto el viento como la precipitación superan sus límites.
     */
    @isTest
    static void testObtenerPronostico_AmbosAdversos() {
        // Viento 48.2 km/h Y precipitación 78% → ambos adversos
        String bodyTomorrow = generarBodyTomorrow(48.2, 78, 15.8);
        Test.setMock(HttpCalloutMock.class, new MockMultiCallout(bodyTomorrow, 200));

        Test.startTest();
        Map<String, Object> resultado = WeatherService.obtenerPronostico(DIRECCION_PRUEBA, FECHA_PRUEBA);
        Test.stopTest();

        System.assertEquals(true, (Boolean) resultado.get('esAdverso'),
            'Debe ser adverso cuando viento Y precipitación superan los límites');

        String motivo = (String) resultado.get('motivo');
        System.assert(motivo.contains('Viento'),
            'El motivo debe mencionar el viento');
        System.assert(motivo.contains('lluvia'),
            'El motivo debe mencionar la precipitación');
        System.assert(motivo.contains('|'),
            'El motivo debe separar los dos problemas con |');
    }

    /**
     * @description Verifica el umbral exacto: viento = 40.0 km/h no es adverso
     *              (la condición es estrictamente mayor que 40, no mayor o igual).
     */
    @isTest
    static void testObtenerPronostico_VientoEnElLimiteExacto() {
        // 40.0 km/h exactos → NO adverso (la lógica es: > 40, no >= 40)
        String bodyTomorrow = generarBodyTomorrow(40.0, 30, 18.0);
        Test.setMock(HttpCalloutMock.class, new MockMultiCallout(bodyTomorrow, 200));

        Test.startTest();
        Map<String, Object> resultado = WeatherService.obtenerPronostico(DIRECCION_PRUEBA, FECHA_PRUEBA);
        Test.stopTest();

        System.assertEquals(false, (Boolean) resultado.get('esAdverso'),
            'Con viento exactamente en 40 km/h no debe considerarse adverso (límite estricto > 40)');
    }

    /**
     * @description Verifica el umbral exacto: precipitación = 70% no es adversa
     *              (la condición es estrictamente mayor que 70, no mayor o igual).
     */
    @isTest
    static void testObtenerPronostico_PrecipitacionEnElLimiteExacto() {
        // 70% exacto → NO adverso (la lógica es: > 70, no >= 70)
        String bodyTomorrow = generarBodyTomorrow(20.0, 70, 18.0);
        Test.setMock(HttpCalloutMock.class, new MockMultiCallout(bodyTomorrow, 200));

        Test.startTest();
        Map<String, Object> resultado = WeatherService.obtenerPronostico(DIRECCION_PRUEBA, FECHA_PRUEBA);
        Test.stopTest();

        System.assertEquals(false, (Boolean) resultado.get('esAdverso'),
            'Con precipitación exactamente en 70% no debe considerarse adversa (límite estricto > 70)');
    }

    // ============================================================
    // Tests: validaciones de entrada
    // ============================================================

    /**
     * @description Verifica que se lance WeatherException al pasar dirección vacía.
     *              No debe realizarse ningún callout HTTP.
     */
    @isTest
    static void testObtenerPronostico_DireccionVacia() {
        Test.startTest();
        try {
            WeatherService.obtenerPronostico('', FECHA_PRUEBA);
            System.assert(false, 'Debería haber lanzado WeatherException');
        } catch (WeatherService.WeatherException ex) {
            System.assert(ex.getMessage().contains('no puede estar vacía'),
                'El mensaje debe indicar que la dirección está vacía');
        }
        Test.stopTest();
    }

    /**
     * @description Verifica que se lance WeatherException al pasar fecha nula.
     */
    @isTest
    static void testObtenerPronostico_FechaNula() {
        Test.startTest();
        try {
            WeatherService.obtenerPronostico(DIRECCION_PRUEBA, null);
            System.assert(false, 'Debería haber lanzado WeatherException');
        } catch (WeatherService.WeatherException ex) {
            System.assert(ex.getMessage().contains('fecha'),
                'El mensaje debe mencionar que la fecha es nula');
        }
        Test.stopTest();
    }

    /**
     * @description Verifica que se lance WeatherException si la geocodificación falla.
     *              Simula un error HTTP 500 en la llamada a Google.
     */
    @isTest
    static void testObtenerPronostico_FallaGeocodificacion() {
        // Google retorna 500 → GeocodeService lanza excepción → WeatherService la propaga
        Test.setMock(HttpCalloutMock.class, new MockGoogleFalla());

        Test.startTest();
        try {
            WeatherService.obtenerPronostico(DIRECCION_PRUEBA, FECHA_PRUEBA);
            System.assert(false, 'Debería haber lanzado WeatherException');
        } catch (WeatherService.WeatherException ex) {
            System.assert(ex.getMessage().contains('coordenadas'),
                'El mensaje debe indicar que falló la obtención de coordenadas');
        }
        Test.stopTest();
    }

    /**
     * @description Verifica que se lance WeatherException cuando Tomorrow.io
     *              retorna un código HTTP de error (401 - sin autorización).
     */
    @isTest
    static void testObtenerPronostico_ErrorHttpTomorrowIO() {
        // Tomorrow.io retorna 401 Unauthorized (API Key inválida)
        String bodyError = '{"code":401001,"type":"Unauthorized","message":"API key is invalid"}';
        Test.setMock(HttpCalloutMock.class, new MockMultiCallout(bodyError, 401));

        Test.startTest();
        try {
            WeatherService.obtenerPronostico(DIRECCION_PRUEBA, FECHA_PRUEBA);
            System.assert(false, 'Debería haber lanzado WeatherException');
        } catch (WeatherService.WeatherException ex) {
            System.assert(ex.getMessage().contains('401'),
                'El mensaje debe mencionar el código HTTP 401');
        }
        Test.stopTest();
    }

    /**
     * @description Verifica que se lance WeatherException cuando la fecha solicitada
     *              no está dentro del rango del forecast devuelto por Tomorrow.io.
     *              Simula un forecast que cubre solo el 1 de junio, no el 6.
     */
    @isTest
    static void testObtenerPronostico_FechaNoEncontradaEnForecast() {
        // El forecast solo tiene datos para el 2026-06-01, pero pedimos el 2026-06-06
        String bodyFechaDistinta = generarBodyTomorrowFechaDistinta();
        Test.setMock(HttpCalloutMock.class, new MockMultiCallout(bodyFechaDistinta, 200));

        Test.startTest();
        try {
            WeatherService.obtenerPronostico(DIRECCION_PRUEBA, FECHA_PRUEBA);
            System.assert(false, 'Debería haber lanzado WeatherException');
        } catch (WeatherService.WeatherException ex) {
            System.assert(ex.getMessage().contains('2026-06-06'),
                'El mensaje debe indicar la fecha que no se encontró');
        }
        Test.stopTest();
    }

    // ============================================================
    // Tests: método parsearRespuesta (privado, accedido via @TestVisible)
    // ============================================================

    /**
     * @description Verifica el parseo directo del JSON de Tomorrow.io.
     *              Comprueba que los tres valores se extraigan correctamente
     *              incluso cuando el JSON devuelve enteros en lugar de decimales.
     */
    @isTest
    static void testParsearRespuesta_ExtraccionCorrecta() {
        // JSON con valores enteros (como podría devolver la API real)
        String bodyConEnteros =
            '{"timelines":{"daily":[{"time":"2026-06-06T06:00:00Z",'
            + '"values":{"windSpeedAvg":48,"precipitationProbabilityAvg":78,"temperatureAvg":15}}]}}';

        Test.startTest();
        Map<String, Object> datos = WeatherService.parsearRespuesta(bodyConEnteros, FECHA_PRUEBA);
        Test.stopTest();

        System.assertNotEquals(null, datos, 'El resultado del parseo no debe ser nulo');
        System.assertEquals(48.0, (Decimal) datos.get('velocidadViento'), 'Viento debe ser 48');
        System.assertEquals(78.0, (Decimal) datos.get('precipitacion'),   'Precipitación debe ser 78');
        System.assertEquals(15.0, (Decimal) datos.get('temperatura'),     'Temperatura debe ser 15');
    }

    /**
     * @description Verifica que parsearRespuesta lance WeatherException cuando
     *              el array daily está vacío.
     */
    @isTest
    static void testParsearRespuesta_ArrayVacio() {
        String bodyVacio = '{"timelines":{"daily":[]}}';

        Test.startTest();
        try {
            WeatherService.parsearRespuesta(bodyVacio, FECHA_PRUEBA);
            System.assert(false, 'Debería haber lanzado WeatherException');
        } catch (WeatherService.WeatherException ex) {
            System.assert(ex.getMessage().contains('pronóstico'),
                'El mensaje debe indicar que no hay datos de pronóstico');
        }
        Test.stopTest();
    }
}
