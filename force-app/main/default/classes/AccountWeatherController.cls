/**
 * @description Controlador Apex para el componente LWC accountWeather.
 *              Lee las coordenadas de latitud y longitud del registro de Account
 *              y delega la consulta climática a WeatherService.
 *
 *              Campos utilizados de Account:
 *                - BillingLatitude  (estándar, parte de BillingAddress)
 *                - BillingLongitude (estándar, parte de BillingAddress)
 *
 *              Si la org usa campos custom (ej: Latitude__c, Longitude__c),
 *              reemplazar los nombres en la consulta SOQL y en los accesos
 *              al objeto Account.
 *
 * @author      Desarrollo Salesforce
 * @date        2026-06-04
 */
public with sharing class AccountWeatherController {

    /**
     * @description Obtiene el pronóstico climático para las coordenadas almacenadas
     *              en el registro de Account indicado, para una fecha específica.
     *
     * @param  accountId  Id del registro de Account.
     * @param  fecha      Fecha en formato 'YYYY-MM-DD' (string ISO 8601).
     *                    Ejemplo: '2026-06-06'
     *
     * @return Map<String, Object> con el pronóstico:
     *           - 'esAdverso'       (Boolean)  → true si las condiciones son peligrosas
     *           - 'motivo'          (String)   → descripción del motivo adverso
     *           - 'velocidadViento' (Decimal)  → viento en km/h
     *           - 'precipitacion'   (Decimal)  → probabilidad de lluvia en %
     *           - 'temperatura'     (Decimal)  → temperatura en °C
     *
     * @throws AuraHandledException si la Account no tiene coordenadas configuradas,
     *         si la fecha es inválida, o si falla la consulta a Tomorrow.io.
     */
    @AuraEnabled(cacheable=false)
    public static Map<String, Object> getWeatherByAccountId(Id accountId, String fecha) {

        System.debug('[AccountWeatherController] accountId: ' + accountId + ' | fecha: ' + fecha);

        // --- Lectura de coordenadas desde el registro de Account ---
        // Una sola consulta SOQL (respeta governor limits)
        Account cuenta;
        try {
            cuenta = [
                SELECT BillingLatitude, BillingLongitude, Name
                FROM   Account
                WHERE  Id = :accountId
                LIMIT  1
            ];
        } catch (Exception ex) {
            throw new AuraHandledException('No se pudo obtener el registro de Account: ' + ex.getMessage());
        }

        // --- Validación: la Account debe tener coordenadas cargadas ---
        if (cuenta.BillingLatitude == null || cuenta.BillingLongitude == null) {
            throw new AuraHandledException(
                'La cuenta "' + cuenta.Name + '" no tiene coordenadas de ubicación configuradas. '
                + 'Completar los campos BillingLatitude y BillingLongitude.'
            );
        }

        System.debug('[AccountWeatherController] Coordenadas de "' + cuenta.Name + '": '
            + 'Lat=' + cuenta.BillingLatitude + ' | Lng=' + cuenta.BillingLongitude);

        // --- Conversión de la fecha string a tipo Date ---
        Date fechaInstalacion;
        try {
            // Date.valueOf acepta 'YYYY-MM-DD' directamente
            fechaInstalacion = Date.valueOf(fecha);
        } catch (Exception ex) {
            throw new AuraHandledException(
                'Formato de fecha inválido: "' + fecha + '". Se esperaba YYYY-MM-DD.'
            );
        }

        // --- Delegación al servicio de clima (sin geocodificación) ---
        try {
            return WeatherService.obtenerPronosticoPorCoordenadas(
                cuenta.BillingLatitude,
                cuenta.BillingLongitude,
                fechaInstalacion
            );
        } catch (WeatherService.WeatherException ex) {
            System.debug('[AccountWeatherController] Error en WeatherService: ' + ex.getMessage());
            throw new AuraHandledException(ex.getMessage());
        }
    }

    /**
     * @description Obtiene el pronóstico climático a partir de coordenadas recibidas directamente
     *              (sin consulta SOQL). Diseñado para uso desde OmniScript, donde lat/lng
     *              ya están disponibles en el JSON del proceso.
     *
     * @param  lat    Latitud decimal. Ej: -31.4201
     * @param  lng    Longitud decimal. Ej: -64.1888
     * @param  fecha  Fecha en formato 'YYYY-MM-DD'. Ej: '2026-06-10'
     *
     * @return Map<String, Object> con: esAdverso, motivo, velocidadViento, precipitacion, temperatura
     * @throws AuraHandledException si la fecha es inválida, las coordenadas son nulas,
     *         o si falla la consulta a Tomorrow.io.
     */
    @AuraEnabled(cacheable=false)
    public static Map<String, Object> getWeatherByCoordinates(Decimal lat, Decimal lng, String fecha) {

        System.debug('[AccountWeatherController] getWeatherByCoordinates | lat: ' + lat
            + ' | lng: ' + lng + ' | fecha: ' + fecha);

        // Validar que las coordenadas no sean nulas
        if (lat == null || lng == null) {
            throw new AuraHandledException(
                'Las coordenadas de latitud y longitud no pueden ser nulas.'
            );
        }

        // Convertir fecha String → Date (valida formato YYYY-MM-DD)
        Date fechaInstalacion;
        try {
            fechaInstalacion = Date.valueOf(fecha);
        } catch (Exception ex) {
            throw new AuraHandledException(
                'Formato de fecha inválido: "' + fecha + '". Se esperaba YYYY-MM-DD.'
            );
        }

        // Delegar a WeatherService — valida lat/lng nulos internamente
        try {
            return WeatherService.obtenerPronosticoPorCoordenadas(lat, lng, fechaInstalacion);
        } catch (WeatherService.WeatherException ex) {
            System.debug('[AccountWeatherController] Error en WeatherService: ' + ex.getMessage());
            throw new AuraHandledException(ex.getMessage());
        }
    }
}
