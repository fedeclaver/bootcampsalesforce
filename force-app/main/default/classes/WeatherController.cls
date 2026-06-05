public with sharing class WeatherController {

    @AuraEnabled(cacheable=true)
    public static Map<String, Object> getWeatherByContactId(Id contactId) {

        // 1. Traemos también MailingPostalCode como fallback
        Contact contact = [
            SELECT MailingCity, MailingCountry, MailingState, MailingPostalCode
            FROM Contact
            WHERE Id = :contactId
            LIMIT 1
        ];

        // 2. Intentamos armar la query de ubicación
        String queryParam = buildQueryParam(contact);

        if (String.isBlank(queryParam)) {
            throw new AuraHandledException(
                'El contacto no tiene Ciudad ni Código Postal configurados.'
            );
        }

        // 3. Leer configuración desde Custom Metadata
        Weather_Config__mdt config = [
            SELECT API_Key__c, Base_URL__c
            FROM Weather_Config__mdt
            WHERE DeveloperName = 'Default'
            LIMIT 1
        ];

        // 4. Construir el endpoint
        String endpoint = config.Base_URL__c
            + '?' + queryParam
            + '&appid=' + config.API_Key__c
            + '&units=metric'
            + '&lang=es';

        // 5. HTTP callout
        HttpRequest req = new HttpRequest();
        req.setEndpoint(endpoint);
        req.setMethod('GET');
        req.setTimeout(10000);

        Http http = new Http();
        HttpResponse res = http.send(req);

        // 6. Manejo de error con detalle
        if (res.getStatusCode() != 200) {
            String apiMessage = '';
            try {
                Map<String, Object> errBody = (Map<String, Object>) JSON.deserializeUntyped(res.getBody());
                apiMessage = ' | API dice: ' + errBody.get('message');
            } catch (Exception ex) {
                apiMessage = ' | Body: ' + res.getBody();
            }
            throw new AuraHandledException(
                'Error ' + res.getStatusCode() + ' (query: ' + queryParam + ')' + apiMessage
            );
        }

        // 7. Parsear y devolver
        Map<String, Object> body = (Map<String, Object>) JSON.deserializeUntyped(res.getBody());
        return parseWeatherData(body, queryParam);
    }

    /**
     * Estrategia de búsqueda:
     *   1° opción → q=Ciudad,Pais          (más preciso)
     *   2° opción → zip=CodigoPostal,XX    (fallback cuando no hay ciudad)
     */
    private static String buildQueryParam(Contact c) {

        // Opción 1: tenemos ciudad
        if (!String.isBlank(c.MailingCity)) {
            List<String> parts = new List<String>{ c.MailingCity };
            if (!String.isBlank(c.MailingState))   parts.add(c.MailingState);
            if (!String.isBlank(c.MailingCountry)) parts.add(c.MailingCountry);
            return 'q=' + EncodingUtil.urlEncode(String.join(parts, ','), 'UTF-8');
        }

        // Opción 2: solo tenemos código postal
        if (!String.isBlank(c.MailingPostalCode)) {
            String countryCode = getCountryCode(c.MailingCountry);
            String zip = c.MailingPostalCode.trim();
            if (!String.isBlank(countryCode)) {
                return 'zip=' + EncodingUtil.urlEncode(zip + ',' + countryCode, 'UTF-8');
            }
            return 'zip=' + EncodingUtil.urlEncode(zip, 'UTF-8');
        }

        return ''; // No hay datos suficientes
    }

    /**
     * Convierte nombre de país al código ISO 3166-1 alpha-2
     * que requiere OpenWeatherMap para búsquedas por zip.
     */
    private static String getCountryCode(String countryName) {
        if (String.isBlank(countryName)) return '';

        Map<String, String> codes = new Map<String, String>{
            'argentina'      => 'AR',
            'brasil'         => 'BR',
            'brazil'         => 'BR',
            'chile'          => 'CL',
            'colombia'       => 'CO',
            'mexico'         => 'MX',
            'méxico'         => 'MX',
            'peru'           => 'PE',
            'perú'           => 'PE',
            'uruguay'        => 'UY',
            'paraguay'       => 'PY',
            'bolivia'        => 'BO',
            'venezuela'      => 'VE',
            'españa'         => 'ES',
            'spain'          => 'ES',
            'united states'  => 'US',
            'estados unidos' => 'US',
            'germany'        => 'DE',
            'alemania'       => 'DE',
            'france'         => 'FR',
            'francia'        => 'FR',
            'italy'          => 'IT',
            'italia'         => 'IT'
        };

        return codes.get(countryName.toLowerCase().trim()) ?? '';
    }

    private static Map<String, Object> parseWeatherData(Map<String, Object> body, String query) {
        Map<String, Object> result = new Map<String, Object>();

        Map<String, Object> main = (Map<String, Object>) body.get('main');
        result.put('temperature', main.get('temp'));
        result.put('feelsLike',   main.get('feels_like'));
        result.put('humidity',    main.get('humidity'));
        result.put('tempMin',     main.get('temp_min'));
        result.put('tempMax',     main.get('temp_max'));

        List<Object> weatherList = (List<Object>) body.get('weather');
        Map<String, Object> weatherInfo = (Map<String, Object>) weatherList[0];
        result.put('description', weatherInfo.get('description'));
        result.put('icon',        weatherInfo.get('icon'));
        result.put('iconUrl',     'https://openweathermap.org/img/wn/' + weatherInfo.get('icon') + '@2x.png');

        Map<String, Object> wind = (Map<String, Object>) body.get('wind');
        result.put('windSpeed', wind.get('speed'));

        result.put('cityName', body.get('name'));
        result.put('query',    query);

        return result;
    }
}
