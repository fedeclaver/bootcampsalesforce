/**
 * @description Servicio de geolocalización que convierte una dirección de texto
 *              en coordenadas geográficas (latitud y longitud) utilizando la
 *              Google Maps Geocoding API.
 *
 *              La API Key y el endpoint se leen desde el Custom Metadata Type
 *              API_Configuration__mdt con Service__c = 'GoogleGeocoding'.
 *
 *              Límite de uso de Google Geocoding API: 25.000 solicitudes/día (plan gratuito).
 *
 * @author      Desarrollo Salesforce
 * @date        2026-06-04
 * @version     1.0
 */
public with sharing class GeocodeService {

    // ============================================================
    // Excepción personalizada
    // ============================================================

    /**
     * @description Excepción lanzada cuando ocurre un error en el proceso de geocodificación.
     *              Permite al código llamador identificar y manejar errores específicos
     *              de este servicio sin atrapar excepciones genéricas.
     */
    public class GeocodeException extends Exception {}

    // ============================================================
    // Método público principal
    // ============================================================

    /**
     * @description Convierte una dirección de texto en coordenadas geográficas
     *              consultando la Google Maps Geocoding API.
     *
     *              Flujo interno:
     *                1. Valida que la dirección no esté vacía.
     *                2. Lee la configuración desde API_Configuration__mdt.
     *                3. Construye la URL y realiza el callout HTTP GET.
     *                4. Parsea la respuesta JSON y extrae latitud/longitud.
     *
     * @param  direccion  Dirección completa en texto libre.
     *                    Ejemplo: "Av. Hipólito Yrigoyen 455, Córdoba, Argentina"
     *
     * @return Map<String, Decimal> con las claves:
     *           - 'latitud'   → Latitud decimal  (ej: -31.4201)
     *           - 'longitud'  → Longitud decimal (ej: -64.1888)
     *
     * @throws GeocodeException si la dirección está vacía, si la API retorna
     *         un estado distinto de 'OK', o si ocurre un error de comunicación.
     */
    public static Map<String, Decimal> obtenerCoordenadas(String direccion) {

        System.debug('[GeocodeService] ========== Inicio geocodificación ==========');
        System.debug('[GeocodeService] Dirección recibida: ' + direccion);

        // --- Validación de entrada ---
        // Se rechaza la dirección vacía antes de consumir créditos de la API
        if (String.isBlank(direccion)) {
            throw new GeocodeException('La dirección no puede estar vacía.');
        }

        // --- Lectura de configuración desde Custom Metadata ---
        // No se hardcodea ningún valor sensible; todo viene del CMT
        API_Configuration__mdt configuracion = obtenerConfiguracion('GoogleGeocoding');

        // --- Construcción de la URL del endpoint ---
        // Formato estándar de la Geocoding API v1:
        // <endpoint>?address=<direccion_urlencoded>&key=<api_key>
        String url = configuracion.Endpoint__c
            + '?address=' + EncodingUtil.urlEncode(direccion, 'UTF-8')
            + '&key='     + configuracion.API_Key__c;

        System.debug('[GeocodeService] Endpoint base: ' + configuracion.Endpoint__c);
        System.debug('[GeocodeService] URL construida (sin API Key visible en log)');

        // --- Llamada HTTP a la API ---
        HttpResponse respuesta = realizarCallout(url);

        // --- Parseo de la respuesta JSON ---
        // Estructura de respuesta de Google Geocoding API:
        // {
        //   "status": "OK",
        //   "results": [{
        //     "geometry": {
        //       "location": { "lat": -31.4201, "lng": -64.1888 }
        //     }
        //   }]
        // }
        Map<String, Object> cuerpo = (Map<String, Object>) JSON.deserializeUntyped(respuesta.getBody());

        // Verificar el campo "status" que retorna Google
        String estado = (String) cuerpo.get('status');
        System.debug('[GeocodeService] Estado de respuesta de Google: ' + estado);

        if (estado != 'OK') {
            // Estados posibles de error: ZERO_RESULTS, OVER_DAILY_LIMIT,
            // OVER_QUERY_LIMIT, REQUEST_DENIED, INVALID_REQUEST, UNKNOWN_ERROR
            String mensajeError = 'No se pudo geocodificar la dirección "' + direccion
                + '". Estado Google API: ' + estado;
            System.debug('[GeocodeService] ERROR: ' + mensajeError);
            throw new GeocodeException(mensajeError);
        }

        // Navegar por la jerarquía: results[0] → geometry → location
        List<Object> resultados = (List<Object>) cuerpo.get('results');

        if (resultados == null || resultados.isEmpty()) {
            throw new GeocodeException(
                'La respuesta de Google no contiene resultados para: ' + direccion
            );
        }

        Map<String, Object> primerResultado = (Map<String, Object>) resultados[0];
        Map<String, Object> geometria       = (Map<String, Object>) primerResultado.get('geometry');
        Map<String, Object> ubicacion       = (Map<String, Object>) geometria.get('location');

        // Extraer coordenadas con cast a Decimal
        Decimal latitud  = (Decimal) ubicacion.get('lat');
        Decimal longitud = (Decimal) ubicacion.get('lng');

        System.debug('[GeocodeService] Coordenadas obtenidas → Latitud: '
            + latitud + ' | Longitud: ' + longitud);
        System.debug('[GeocodeService] ========== Fin geocodificación ==========');

        // --- Retorno del resultado ---
        return new Map<String, Decimal>{
            'latitud'  => latitud,
            'longitud' => longitud
        };
    }

    // ============================================================
    // Métodos privados de soporte
    // ============================================================

    /**
     * @description Consulta el Custom Metadata Type API_Configuration__mdt
     *              para obtener la configuración del servicio indicado.
     *
     *              Se ejecuta una única consulta SOQL (respeta governor limits:
     *              máximo 100 SOQL por transacción). No hay SOQL dentro de loops.
     *
     * @param  nombreServicio  Valor de Service__c a buscar. Ej: 'GoogleGeocoding'
     * @return API_Configuration__mdt con los campos: Service__c, API_Key__c,
     *         Endpoint__c, IsActive__c.
     * @throws GeocodeException si no existe ningún registro activo para ese servicio.
     */
    @TestVisible
    private static API_Configuration__mdt obtenerConfiguracion(String nombreServicio) {
        // Una sola consulta SOQL; el filtro IsActive__c = true permite
        // deshabilitar un servicio sin modificar código
        List<API_Configuration__mdt> configs = [
            SELECT Service__c, API_Key__c, Endpoint__c, IsActive__c
            FROM   API_Configuration__mdt
            WHERE  Service__c  = :nombreServicio
               AND IsActive__c = true
            LIMIT  1
        ];

        if (configs.isEmpty()) {
            throw new GeocodeException(
                'No se encontró configuración activa en API_Configuration__mdt '
                + 'para el servicio: ' + nombreServicio
            );
        }

        System.debug('[GeocodeService] Configuración cargada para servicio: ' + nombreServicio);
        return configs[0];
    }

    /**
     * @description Ejecuta el callout HTTP GET al endpoint indicado.
     *              Timeout configurado a 10 segundos para no bloquear transacciones.
     *
     * @param  url  URL completa del endpoint incluyendo todos los parámetros de query.
     * @return HttpResponse con la respuesta del servidor externo.
     * @throws GeocodeException si el servidor retorna un código HTTP distinto a 200,
     *         o si ocurre una excepción de red (timeout, DNS failure, etc.).
     */
    @TestVisible
    private static HttpResponse realizarCallout(String url) {
        HttpRequest solicitud = new HttpRequest();
        solicitud.setEndpoint(url);
        solicitud.setMethod('GET');
        solicitud.setTimeout(10000); // 10.000 ms = 10 segundos (máximo recomendado)

        Http http = new Http();
        HttpResponse respuesta;

        try {
            respuesta = http.send(solicitud);
            System.debug('[GeocodeService] Callout ejecutado. Código HTTP: '
                + respuesta.getStatusCode());
        } catch (Exception ex) {
            // Captura errores de red: timeout, sin conectividad, SSL, etc.
            System.debug('[GeocodeService] Excepción en callout HTTP: ' + ex.getMessage());
            throw new GeocodeException(
                'Error de comunicación con Google Geocoding API: ' + ex.getMessage()
            );
        }

        // Validar que el servidor respondió correctamente
        if (respuesta.getStatusCode() != 200) {
            System.debug('[GeocodeService] Código HTTP inesperado: '
                + respuesta.getStatusCode() + ' | Body: ' + respuesta.getBody());
            throw new GeocodeException(
                'Error HTTP ' + respuesta.getStatusCode()
                + ' al llamar a Google Geocoding API. Respuesta: ' + respuesta.getBody()
            );
        }

        return respuesta;
    }
}
