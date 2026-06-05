/**
 * @description Servicio de pronóstico climático que determina si las condiciones
 *              meteorológicas son adversas para realizar instalaciones técnicas
 *              en una dirección y fecha específicas.
 *
 *              Flujo del servicio:
 *                1. Recibe una dirección de texto y una fecha de instalación.
 *                2. Llama a GeocodeService para convertir la dirección en coordenadas.
 *                3. Consulta Tomorrow.io API (v4/weather/forecast) con esas coordenadas.
 *                4. Extrae del pronóstico: velocidad de viento, precipitación y temperatura.
 *                5. Evalúa si las condiciones son adversas según los umbrales definidos.
 *                6. Retorna un mapa con todos los datos y la evaluación.
 *
 *              Criterio de condición ADVERSA (cualquiera de las dos):
 *                - Velocidad del viento > 40 km/h
 *                - Probabilidad de precipitación > 70%
 *
 *              Límite de uso Tomorrow.io API: 1.000 solicitudes/día (plan gratuito).
 *              La API Key y el endpoint se leen desde API_Configuration__mdt
 *              con Service__c = 'TomorrowIO'.
 *
 * @author      Desarrollo Salesforce
 * @date        2026-06-04
 * @version     1.0
 *
 * @example
 *   String direccion = 'Av. Hipólito Yrigoyen 455, Córdoba, Argentina';
 *   Date fechaInstalacion = Date.newInstance(2026, 6, 6);
 *
 *   Map<String, Object> clima = WeatherService.obtenerPronostico(direccion, fechaInstalacion);
 *
 *   if ((Boolean) clima.get('esAdverso')) {
 *       System.debug('ALERTA: ' + clima.get('motivo'));
 *   }
 */
public with sharing class WeatherService {

    // ============================================================
    // Excepción personalizada
    // ============================================================

    /**
     * @description Excepción lanzada cuando ocurre un error en el servicio de clima.
     *              Encapsula errores propios de este servicio para que el código
     *              llamador pueda distinguirlos de otros tipos de fallo.
     */
    public class WeatherException extends Exception {}

    // ============================================================
    // Constantes: umbrales de condición adversa
    // ============================================================

    /**
     * @description Velocidad de viento máxima aceptable en km/h.
     *              Superar este valor activa la alerta de condición adversa.
     *              Marcado @TestVisible para poder ser referenciado en pruebas unitarias.
     */
    @TestVisible
    private static final Decimal LIMITE_VIENTO_KMH = 40;

    /**
     * @description Probabilidad de precipitación máxima aceptable en porcentaje.
     *              Superar este valor activa la alerta de condición adversa.
     *              Marcado @TestVisible para poder ser referenciado en pruebas unitarias.
     */
    @TestVisible
    private static final Decimal LIMITE_PRECIPITACION_PCT = 70;

    // ============================================================
    // Método público principal
    // ============================================================

    /**
     * @description Obtiene el pronóstico climático para una dirección y fecha dadas,
     *              y evalúa si las condiciones son aptas para realizar una instalación
     *              técnica exterior.
     *
     * @param  direccion          Dirección completa en texto libre.
     *                            Ejemplo: "Av. Hipólito Yrigoyen 455, Córdoba, Argentina"
     * @param  fechaInstalacion   Fecha para la cual se solicita el pronóstico.
     *
     * @return Map<String, Object> con las siguientes claves:
     *           - 'esAdverso'        (Boolean)  → true si las condiciones son peligrosas
     *           - 'motivo'           (String)   → descripción del motivo adverso (vacío si no hay)
     *           - 'velocidadViento'  (Decimal)  → velocidad del viento en km/h
     *           - 'precipitacion'    (Decimal)  → probabilidad de precipitación en %
     *           - 'temperatura'      (Decimal)  → temperatura promedio del día en °C
     *
     * @throws WeatherException si la dirección está vacía, la fecha es nula,
     *         falla la geocodificación, o falla la consulta a Tomorrow.io.
     */
    public static Map<String, Object> obtenerPronostico(String direccion, Date fechaInstalacion) {

        System.debug('[WeatherService] ========== Inicio consulta climática ==========');
        System.debug('[WeatherService] Dirección: ' + direccion);
        System.debug('[WeatherService] Fecha instalación: ' + fechaInstalacion);

        // --- Validaciones de entrada ---
        // Se valida antes de realizar cualquier callout para no desperdiciar límites de API
        if (String.isBlank(direccion)) {
            throw new WeatherException('La dirección no puede estar vacía.');
        }
        if (fechaInstalacion == null) {
            throw new WeatherException('La fecha de instalación no puede ser nula.');
        }

        // ----------------------------------------
        // PASO 1: Geocodificación de la dirección
        // ----------------------------------------
        // Se delega a GeocodeService para obtener latitud y longitud.
        // Si falla, se captura la excepción y se relanza como WeatherException
        // para que el llamador reciba siempre el mismo tipo de error.
        System.debug('[WeatherService] Paso 1: Geocodificando dirección...');

        Map<String, Decimal> coordenadas;
        try {
            coordenadas = GeocodeService.obtenerCoordenadas(direccion);
        } catch (GeocodeService.GeocodeException ex) {
            System.debug('[WeatherService] Error en geocodificación: ' + ex.getMessage());
            throw new WeatherException(
                'No se pudieron obtener las coordenadas de la dirección: ' + ex.getMessage()
            );
        }

        Decimal latitud  = coordenadas.get('latitud');
        Decimal longitud = coordenadas.get('longitud');
        System.debug('[WeatherService] Coordenadas → Lat: ' + latitud + ' | Lng: ' + longitud);

        // ----------------------------------------
        // PASO 2: Lectura de configuración
        // ----------------------------------------
        System.debug('[WeatherService] Paso 2: Leyendo configuración de Tomorrow.io...');
        API_Configuration__mdt configuracion = obtenerConfiguracion('TomorrowIO');

        // ----------------------------------------
        // PASO 3: Construcción del endpoint
        // ----------------------------------------
        // Tomorrow.io v4 Forecast API:
        // GET <endpoint>?location=<lat>,<lng>&apikey=<key>&units=metric&timesteps=1d
        //
        // El parámetro "timesteps=1d" solicita datos agrupados por día (granularidad diaria),
        // lo que reduce el volumen de datos y el tiempo de parseo.
        // La respuesta incluye un pronóstico de varios días; se filtra por la fecha requerida.
        System.debug('[WeatherService] Paso 3: Construyendo URL del endpoint...');

        String ubicacion = latitud + ',' + longitud;
        String url = configuracion.Endpoint__c
            + '?location=' + EncodingUtil.urlEncode(ubicacion, 'UTF-8')
            + '&apikey='   + configuracion.API_Key__c
            + '&units=metric'
            + '&timesteps=1d'; // Granularidad: datos diarios

        System.debug('[WeatherService] Endpoint base: ' + configuracion.Endpoint__c);
        System.debug('[WeatherService] Ubicación enviada a API: ' + ubicacion);

        // ----------------------------------------
        // PASO 4: Callout HTTP a Tomorrow.io
        // ----------------------------------------
        System.debug('[WeatherService] Paso 4: Realizando callout a Tomorrow.io...');
        HttpResponse respuesta = realizarCallout(url);

        // ----------------------------------------
        // PASO 5: Parseo de la respuesta JSON
        // ----------------------------------------
        // Se extrae el día que coincide con la fechaInstalacion del forecast devuelto
        System.debug('[WeatherService] Paso 5: Parseando respuesta JSON...');
        Map<String, Object> datosClimaticos = parsearRespuesta(respuesta.getBody(), fechaInstalacion);

        Decimal velocidadViento = (Decimal) datosClimaticos.get('velocidadViento');
        Decimal precipitacion   = (Decimal) datosClimaticos.get('precipitacion');
        Decimal temperatura     = (Decimal) datosClimaticos.get('temperatura');

        System.debug('[WeatherService] Datos extraídos → Viento: ' + velocidadViento
            + ' km/h | Precipitación: ' + precipitacion
            + '% | Temperatura: ' + temperatura + '°C');

        // ----------------------------------------
        // PASO 6: Evaluación de condiciones adversas
        // ----------------------------------------
        // La condición es adversa si CUALQUIERA de los dos umbrales se supera (lógica OR)
        Boolean esAdverso = false;
        List<String> motivosAdversos = new List<String>();

        if (velocidadViento > LIMITE_VIENTO_KMH) {
            esAdverso = true;
            motivosAdversos.add(
                'Viento excesivo: ' + velocidadViento + ' km/h (límite: ' + LIMITE_VIENTO_KMH + ' km/h)'
            );
        }

        if (precipitacion > LIMITE_PRECIPITACION_PCT) {
            esAdverso = true;
            motivosAdversos.add(
                'Alta probabilidad de lluvia: ' + precipitacion
                + '% (límite: ' + LIMITE_PRECIPITACION_PCT + '%)'
            );
        }

        String motivo = esAdverso ? String.join(motivosAdversos, ' | ') : '';

        if (esAdverso) {
            System.debug('[WeatherService] *** CONDICIONES ADVERSAS: ' + motivo + ' ***');
        } else {
            System.debug('[WeatherService] Condiciones climáticas aceptables para la instalación.');
        }

        // ----------------------------------------
        // Armado del mapa de resultado final
        // ----------------------------------------
        Map<String, Object> resultado = new Map<String, Object>{
            'esAdverso'       => esAdverso,
            'motivo'          => motivo,
            'velocidadViento' => velocidadViento,
            'precipitacion'   => precipitacion,
            'temperatura'     => temperatura
        };

        System.debug('[WeatherService] ========== Fin consulta climática ==========');
        return resultado;
    }

    // ============================================================
    // Método público por coordenadas (sin geocodificación)
    // ============================================================

    /**
     * @description Variante de obtenerPronostico que recibe coordenadas directamente,
     *              evitando el paso de geocodificación. Útil cuando el objeto de Salesforce
     *              ya tiene los campos de latitud y longitud almacenados (ej: Account).
     *
     * @param  latitud            Latitud decimal. Ej: -31.4201
     * @param  longitud           Longitud decimal. Ej: -64.1888
     * @param  fechaInstalacion   Fecha para la cual se solicita el pronóstico.
     *
     * @return Map<String, Object> idéntico al de obtenerPronostico:
     *           - 'esAdverso'       (Boolean)
     *           - 'motivo'          (String)
     *           - 'velocidadViento' (Decimal)
     *           - 'precipitacion'   (Decimal)
     *           - 'temperatura'     (Decimal)
     *
     * @throws WeatherException si las coordenadas o la fecha son nulas,
     *         o si falla la comunicación con Tomorrow.io.
     */
    public static Map<String, Object> obtenerPronosticoPorCoordenadas(
        Decimal latitud, Decimal longitud, Date fechaInstalacion
    ) {
        System.debug('[WeatherService] ========== Inicio consulta por coordenadas ==========');
        System.debug('[WeatherService] Lat: ' + latitud + ' | Lng: ' + longitud + ' | Fecha: ' + fechaInstalacion);

        // --- Validaciones de entrada ---
        if (latitud == null || longitud == null) {
            throw new WeatherException('Las coordenadas de latitud y longitud no pueden ser nulas.');
        }
        if (fechaInstalacion == null) {
            throw new WeatherException('La fecha de instalación no puede ser nula.');
        }

        // --- Configuración de Tomorrow.io ---
        API_Configuration__mdt configuracion = obtenerConfiguracion('TomorrowIO');

        // --- Construcción del endpoint con las coordenadas recibidas ---
        String ubicacion = latitud + ',' + longitud;
        String url = configuracion.Endpoint__c
            + '?location=' + EncodingUtil.urlEncode(ubicacion, 'UTF-8')
            + '&apikey='   + configuracion.API_Key__c
            + '&units=metric'
            + '&timesteps=1d';

        System.debug('[WeatherService] Ubicación enviada: ' + ubicacion);

        // --- Callout y parseo ---
        HttpResponse respuesta = realizarCallout(url);
        Map<String, Object> datosClimaticos = parsearRespuesta(respuesta.getBody(), fechaInstalacion);

        Decimal velocidadViento = (Decimal) datosClimaticos.get('velocidadViento');
        Decimal precipitacion   = (Decimal) datosClimaticos.get('precipitacion');
        Decimal temperatura     = (Decimal) datosClimaticos.get('temperatura');

        // --- Evaluación de condiciones adversas (misma lógica que obtenerPronostico) ---
        Boolean esAdverso = false;
        List<String> motivosAdversos = new List<String>();

        if (velocidadViento > LIMITE_VIENTO_KMH) {
            esAdverso = true;
            motivosAdversos.add('Viento excesivo: ' + velocidadViento + ' km/h (límite: ' + LIMITE_VIENTO_KMH + ' km/h)');
        }
        if (precipitacion > LIMITE_PRECIPITACION_PCT) {
            esAdverso = true;
            motivosAdversos.add('Alta probabilidad de lluvia: ' + precipitacion + '% (límite: ' + LIMITE_PRECIPITACION_PCT + '%)');
        }

        String motivo = esAdverso ? String.join(motivosAdversos, ' | ') : '';

        System.debug('[WeatherService] Resultado: esAdverso=' + esAdverso + (esAdverso ? ' | ' + motivo : ' | OK'));
        System.debug('[WeatherService] ========== Fin consulta por coordenadas ==========');

        return new Map<String, Object>{
            'esAdverso'       => esAdverso,
            'motivo'          => motivo,
            'velocidadViento' => velocidadViento,
            'precipitacion'   => precipitacion,
            'temperatura'     => temperatura
        };
    }

    // ============================================================
    // Métodos privados de soporte
    // ============================================================

    /**
     * @description Consulta el Custom Metadata Type API_Configuration__mdt
     *              para obtener la configuración del servicio indicado.
     *
     *              Esta consulta SOQL se ejecuta una única vez (no dentro de loops),
     *              respetando el governor limit de 100 SOQL por transacción.
     *
     * @param  nombreServicio  Valor de Service__c a buscar. Ej: 'TomorrowIO'
     * @return API_Configuration__mdt con campos: Service__c, API_Key__c,
     *         Endpoint__c, IsActive__c.
     * @throws WeatherException si no existe ningún registro activo para ese servicio.
     */
    @TestVisible
    private static API_Configuration__mdt obtenerConfiguracion(String nombreServicio) {
        // El filtro IsActive__c = true permite suspender un servicio
        // sin necesidad de modificar ni deployar código
        List<API_Configuration__mdt> configs = [
            SELECT Service__c, API_Key__c, Endpoint__c, IsActive__c
            FROM   API_Configuration__mdt
            WHERE  Service__c  = :nombreServicio
               AND IsActive__c = true
            LIMIT  1
        ];

        if (configs.isEmpty()) {
            throw new WeatherException(
                'No se encontró configuración activa en API_Configuration__mdt '
                + 'para el servicio: ' + nombreServicio
            );
        }

        System.debug('[WeatherService] Configuración cargada para servicio: ' + nombreServicio);
        return configs[0];
    }

    /**
     * @description Ejecuta el callout HTTP GET al endpoint de Tomorrow.io.
     *              Timeout de 10 segundos para no consumir tiempo de transacción Apex
     *              (governor limit: máximo 120 segundos de CPU time).
     *
     * @param  url  URL completa del endpoint con todos los parámetros de query.
     * @return HttpResponse con la respuesta del servidor.
     * @throws WeatherException si el servidor retorna código HTTP distinto a 200,
     *         o si ocurre una excepción de red (timeout, DNS, SSL, etc.).
     */
    @TestVisible
    private static HttpResponse realizarCallout(String url) {
        HttpRequest solicitud = new HttpRequest();
        solicitud.setEndpoint(url);
        solicitud.setMethod('GET');
        solicitud.setTimeout(10000); // 10.000 ms = 10 segundos

        Http http = new Http();
        HttpResponse respuesta;

        try {
            respuesta = http.send(solicitud);
            System.debug('[WeatherService] Callout ejecutado. Código HTTP: '
                + respuesta.getStatusCode());
        } catch (Exception ex) {
            // Errores posibles: CalloutException (timeout), UnexpectedException (red)
            System.debug('[WeatherService] Excepción en callout HTTP: ' + ex.getMessage());
            throw new WeatherException(
                'Error de comunicación con Tomorrow.io API: ' + ex.getMessage()
            );
        }

        // Tomorrow.io retorna 200 en éxito; otros códigos son errores
        if (respuesta.getStatusCode() != 200) {
            System.debug('[WeatherService] Código HTTP inesperado: '
                + respuesta.getStatusCode() + ' | Body: ' + respuesta.getBody());
            throw new WeatherException(
                'Error HTTP ' + respuesta.getStatusCode()
                + ' al llamar a Tomorrow.io API. Respuesta: ' + respuesta.getBody()
            );
        }

        System.debug('[WeatherService] Respuesta HTTP 200 OK recibida.');
        return respuesta;
    }

    /**
     * @description Parsea el cuerpo JSON de la respuesta de Tomorrow.io y extrae
     *              los datos climáticos correspondientes a la fecha de instalación.
     *
     *              Estructura esperada del JSON (timesteps=1d):
     *              {
     *                "timelines": {
     *                  "daily": [
     *                    {
     *                      "time": "2026-06-06T06:00:00Z",
     *                      "values": {
     *                        "windSpeedAvg": 48.2,
     *                        "precipitationProbabilityAvg": 78,
     *                        "temperatureAvg": 15.8
     *                      }
     *                    }
     *                  ]
     *                }
     *              }
     *
     *              El loop sobre la lista de días NO contiene consultas SOQL,
     *              respetando los governor limits de Salesforce.
     *
     * @param  jsonBody           Cuerpo de la respuesta HTTP como String JSON.
     * @param  fechaInstalacion   Fecha objetivo para filtrar el pronóstico.
     * @return Map<String, Object> con claves: 'velocidadViento', 'precipitacion', 'temperatura'.
     * @throws WeatherException si la respuesta no contiene datos, o si la fecha
     *         solicitada no está dentro del rango del forecast disponible.
     */
    @TestVisible
    private static Map<String, Object> parsearRespuesta(String jsonBody, Date fechaInstalacion) {

        // Construir la cadena de fecha en formato ISO 8601 (YYYY-MM-DD)
        // para compararla con los timestamps devueltos por Tomorrow.io
        // Ejemplo: 2026-06-06
        String fechaBuscada = String.valueOf(fechaInstalacion.year())
            + '-' + String.valueOf(fechaInstalacion.month()).leftPad(2, '0')
            + '-' + String.valueOf(fechaInstalacion.day()).leftPad(2, '0');

        System.debug('[WeatherService] Buscando datos para la fecha: ' + fechaBuscada);

        // Deserializar el JSON completo a un mapa genérico
        Map<String, Object> cuerpo = (Map<String, Object>) JSON.deserializeUntyped(jsonBody);

        // Navegar por la estructura: raíz → timelines → daily
        Map<String, Object> timelines  = (Map<String, Object>) cuerpo.get('timelines');
        List<Object>        diasForecast = (List<Object>) timelines.get('daily');

        if (diasForecast == null || diasForecast.isEmpty()) {
            throw new WeatherException(
                'La respuesta de Tomorrow.io no contiene datos de pronóstico diario.'
            );
        }

        System.debug('[WeatherService] Días de pronóstico disponibles: ' + diasForecast.size());

        // Iterar sobre los días del forecast para encontrar la fecha solicitada.
        // NO hay SOQL dentro de este loop (cumple con governor limits).
        for (Object diaObj : diasForecast) {
            Map<String, Object> dia       = (Map<String, Object>) diaObj;
            String              timestamp = (String) dia.get('time');

            // El timestamp tiene formato "2026-06-06T06:00:00Z"
            // Se compara solo la porción de fecha (primeros 10 caracteres: YYYY-MM-DD)
            if (timestamp != null && timestamp.startsWith(fechaBuscada)) {

                Map<String, Object> valores = (Map<String, Object>) dia.get('values');

                // Extraer cada valor con conversión segura a Decimal.
                // JSON.deserializeUntyped puede devolver Integer, Long o Decimal
                // dependiendo de si el valor tiene decimales o no.
                Decimal velocidadViento = convertirADecimal(valores.get('windSpeedAvg'));
                Decimal precipitacion   = convertirADecimal(valores.get('precipitationProbabilityAvg'));
                Decimal temperatura     = convertirADecimal(valores.get('temperatureAvg'));

                System.debug('[WeatherService] Datos encontrados para ' + fechaBuscada
                    + ' → Viento: ' + velocidadViento
                    + ' km/h | Precipitación: ' + precipitacion
                    + '% | Temperatura: ' + temperatura + '°C');

                return new Map<String, Object>{
                    'velocidadViento' => velocidadViento,
                    'precipitacion'   => precipitacion,
                    'temperatura'     => temperatura
                };
            }
        }

        // La fecha solicitada no se encontró en el rango del forecast disponible
        // Tomorrow.io plan gratuito generalmente cubre ~5 días hacia adelante
        throw new WeatherException(
            'No se encontraron datos climáticos para la fecha: ' + fechaBuscada
            + '. Verificar que la fecha esté dentro del rango de pronóstico disponible '
            + '(Tomorrow.io plan gratuito: hasta 5 días).'
        );
    }

    /**
     * @description Convierte un valor numérico genérico (Object) a Decimal de forma segura.
     *              Necesario porque JSON.deserializeUntyped() puede retornar distintos
     *              tipos numéricos (Integer, Long, Double) según el valor del JSON.
     *
     *              Estrategia: convertir a String primero y luego parsear como Decimal,
     *              lo cual funciona para cualquier tipo numérico de Apex.
     *
     * @param  valor  El valor numérico obtenido del JSON deserializado. Puede ser null.
     * @return Decimal equivalente, o 0 si el valor es null.
     */
    private static Decimal convertirADecimal(Object valor) {
        if (valor == null) {
            // Si el campo no vino en la respuesta, se asume valor neutro
            System.debug('[WeatherService] Advertencia: valor numérico nulo en respuesta JSON, usando 0.');
            return 0;
        }
        // String.valueOf maneja Integer, Long, Decimal y Double uniformemente
        return Decimal.valueOf(String.valueOf(valor));
    }
}
