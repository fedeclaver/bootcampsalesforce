# AccountWeatherOmni — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Integrar la consulta climática dentro de un OmniScript existente mediante un nuevo método Apex `getWeatherByCoordinates` y un nuevo LWC `accountWeatherOmni` que lee coordenadas del JSON del OmniScript y guarda el resultado (`WeatherCheck`) para que pasos posteriores decidan si agendar cita técnica.

**Architecture:** El nuevo método Apex recibe lat/lng directamente (sin SOQL) y delega a `WeatherService`. El LWC extiende `OmniscriptBaseMixin`, detecta automáticamente el escenario (ClienteExistente vs ClienteNuevo), lee `InstallDate` del JSON, auto-consulta al cargar, y guarda el resultado con `omniApply({ WeatherCheck: result })`.

**Tech Stack:** Apex (Salesforce API v62), LWC, OmniStudio/Vlocity managed package (`vlocity_cmt/omniscriptBaseMixin`), Tomorrow.io API (ya integrada via `WeatherService.cls` existente)

**Spec:** `docs/superpowers/specs/2026-06-05-account-weather-omni-design.md`

---

## File Map

| Archivo | Acción | Responsabilidad |
|---|---|---|
| `force-app/main/default/classes/AccountWeatherController.cls` | Modificar | Agregar método `getWeatherByCoordinates` |
| `force-app/main/default/classes/AccountWeatherController_Test.cls` | Crear | Tests unitarios del nuevo método con mocks HTTP |
| `force-app/main/default/classes/AccountWeatherController_Test.cls-meta.xml` | Crear | Metadata obligatoria de la clase test |
| `force-app/main/default/lwc/accountWeatherOmni/accountWeatherOmni.js` | Crear | Lógica OmniScript: lectura JSON, Apex call, omniApply |
| `force-app/main/default/lwc/accountWeatherOmni/accountWeatherOmni.html` | Crear | Template: spinner, error, aviso, datos climáticos |
| `force-app/main/default/lwc/accountWeatherOmni/accountWeatherOmni.css` | Crear | Estilos (igual que accountWeather.css) |
| `force-app/main/default/lwc/accountWeatherOmni/accountWeatherOmni.js-meta.xml` | Crear | Targets del bundle LWC |

**Archivos que NO se tocan:** `WeatherService.cls`, `accountWeather/*`, `AccountWeatherController.cls-meta.xml`

---

## Referencia rápida: escenarios del OmniScript

**ClienteExistente** (`IPSearchDNIErrorNotFound = "OK"`):
```
omniJsonData.ClienteExistente.Account.BillingLatitude   → lat
omniJsonData.ClienteExistente.Account.BillingLongitude  → lng
omniJsonData.InstallDate                                → fecha (YYYY-MM-DD)
```

**ClienteNuevo / NotFound** (`IPSearchDNIErrorNotFound = "Account NOT FOUND"`):
```
omniJsonData.BillingLatitude   → lat  (raíz del JSON)
omniJsonData.BillingLongitude  → lng  (raíz del JSON)
omniJsonData.InstallDate       → fecha (YYYY-MM-DD)
```

**Resultado que se guarda en JSON:**
```json
{
  "WeatherCheck": {
    "esAdverso": true,
    "motivo": "Viento excesivo: 75 km/h (límite: 40 km/h)",
    "temperatura": 10.0,
    "velocidadViento": 75.0,
    "precipitacion": 80.0
  }
}
```

---

## Task 1: Método Apex `getWeatherByCoordinates` + Tests

**Files:**
- Modify: `force-app/main/default/classes/AccountWeatherController.cls`
- Create: `force-app/main/default/classes/AccountWeatherController_Test.cls`
- Create: `force-app/main/default/classes/AccountWeatherController_Test.cls-meta.xml`

- [ ] **Step 1: Crear `AccountWeatherController_Test.cls-meta.xml`**

```xml
<?xml version="1.0" encoding="UTF-8"?>
<ApexClass xmlns="http://soap.sforce.com/2006/04/metadata">
    <apiVersion>62.0</apiVersion>
    <status>Active</status>
</ApexClass>
```

- [ ] **Step 2: Crear `AccountWeatherController_Test.cls` con los mocks HTTP**

El mock de Tomorrow.io usa la fecha `2026-06-10` — coincide con la que se pasa en los tests.
El formato del body es el que espera `WeatherService.parsearRespuesta` (campo `timelines.daily`).

```java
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
```

- [ ] **Step 3: Deploy solo el test (va a fallar en compilación porque el método aún no existe — es intencional)**

```bash
sf project deploy start \
  --source-dir force-app/main/default/classes/AccountWeatherController_Test.cls \
  --source-dir force-app/main/default/classes/AccountWeatherController_Test.cls-meta.xml
```

Resultado esperado: error de compilación mencionando que `getWeatherByCoordinates` no existe. Confirma que el test está bien orientado.

- [ ] **Step 4: Agregar `getWeatherByCoordinates` a `AccountWeatherController.cls`**

Insertar el siguiente método **al final del cuerpo de la clase**, antes del último `}`:

```java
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
```

- [ ] **Step 5: Deploy del controlador actualizado + test**

```bash
sf project deploy start \
  --source-dir force-app/main/default/classes/AccountWeatherController.cls \
  --source-dir force-app/main/default/classes/AccountWeatherController_Test.cls \
  --source-dir force-app/main/default/classes/AccountWeatherController_Test.cls-meta.xml
```

Resultado esperado: `Deploy Succeeded`

- [ ] **Step 6: Correr los tests y verificar que pasan todos**

```bash
sf apex run test --class-names AccountWeatherController_Test --result-format human --synchronous
```

Resultado esperado:
```
=== Test Results
TEST NAME                                                           OUTCOME  MESSAGE  RUNTIME (MS)
──────────────────────────────────────────────────────────────────  ───────  ───────  ────────────
AccountWeatherController_Test.testGetWeatherByCoordinates_Normal   Pass              ...
AccountWeatherController_Test.testGetWeatherByCoordinates_Adverso  Pass              ...
AccountWeatherController_Test.testGetWeatherByCoordinates_NullLat  Pass              ...
AccountWeatherController_Test.testGetWeatherByCoordinates_NullLng  Pass              ...
AccountWeatherController_Test.testGetWeatherByCoordinates_FechaInvalida Pass         ...
AccountWeatherController_Test.testGetWeatherByCoordinates_ErrorHttp Pass             ...
```

Si algún test falla con "No se encontró configuración activa en API_Configuration__mdt": el Custom Metadata `TomorrowIO` no está en la org — verificar con el admin que el registro exista y tenga `IsActive__c = true`.

- [ ] **Step 7: Commit**

```bash
git add force-app/main/default/classes/AccountWeatherController.cls \
        force-app/main/default/classes/AccountWeatherController_Test.cls \
        force-app/main/default/classes/AccountWeatherController_Test.cls-meta.xml
git commit -m "feat: agregar getWeatherByCoordinates en AccountWeatherController para OmniScript"
```

---

## Task 2: LWC `accountWeatherOmni`

**Files:**
- Create: `force-app/main/default/lwc/accountWeatherOmni/accountWeatherOmni.js`
- Create: `force-app/main/default/lwc/accountWeatherOmni/accountWeatherOmni.html`
- Create: `force-app/main/default/lwc/accountWeatherOmni/accountWeatherOmni.css`
- Create: `force-app/main/default/lwc/accountWeatherOmni/accountWeatherOmni.js-meta.xml`

- [ ] **Step 1: Crear `accountWeatherOmni.js-meta.xml`**

```xml
<?xml version="1.0" encoding="UTF-8"?>
<LightningComponentBundle xmlns="http://soap.sforce.com/2006/04/metadata">
    <apiVersion>62.0</apiVersion>
    <isExposed>true</isExposed>
    <targets>
        <target>lightning__AppPage</target>
    </targets>
</LightningComponentBundle>
```

> Nota: OmniScript no usa targets de metadata para registrar componentes — el registro se hace en el OmniScript Designer. `lightning__AppPage` se incluye solo para que el bundle sea válido.

- [ ] **Step 2: Crear `accountWeatherOmni.js`**

```javascript
import { LightningElement, track } from 'lwc';
import { OmniscriptBaseMixin } from 'vlocity_cmt/omniscriptBaseMixin';
import getWeatherByCoordinates from '@salesforce/apex/AccountWeatherController.getWeatherByCoordinates';

export default class AccountWeatherOmni extends OmniscriptBaseMixin(LightningElement) {

    @track weatherData       = null;
    @track isLoading         = false;
    @track hasError          = false;
    @track errorMessage      = '';
    @track sinCoordenadas    = false;

    // Internos — no reactivos (no cambian tras la carga inicial)
    _lat   = null;
    _lng   = null;
    _fecha = null;

    connectedCallback() {
        const data = this.omniJsonData || {};

        // --- Detectar escenario y extraer coordenadas ---
        // Escenario A: ClienteExistente (account encontrada en búsqueda por DNI)
        const cuenta = data?.ClienteExistente?.Account;
        if (cuenta?.BillingLatitude != null && cuenta?.BillingLongitude != null) {
            this._lat = cuenta.BillingLatitude;
            this._lng = cuenta.BillingLongitude;
        }
        // Escenario B: ClienteNuevo / NotFound (coordenadas en raíz del JSON)
        else if (data?.BillingLatitude != null && data?.BillingLongitude != null) {
            this._lat = data.BillingLatitude;
            this._lng = data.BillingLongitude;
        }

        // Fecha de instalación del paso anterior del OmniScript
        this._fecha = data?.InstallDate || null;

        // Auto-consultar si hay datos suficientes
        if (this._lat != null && this._lng != null && this._fecha) {
            this._consultarClima();
        } else {
            this.sinCoordenadas = true;
        }
    }

    // Intento manual desde el botón "Reintentar" (solo visible en estado error)
    handleReintentar() {
        if (this._lat != null && this._lng != null && this._fecha) {
            this._consultarClima();
        }
    }

    _consultarClima() {
        this.isLoading   = true;
        this.hasError    = false;
        this.weatherData = null;

        getWeatherByCoordinates({
            lat:   this._lat,
            lng:   this._lng,
            fecha: this._fecha
        })
        .then(result => {
            this.weatherData = result;
            this.isLoading   = false;
            // Guardar resultado en el JSON del OmniScript para pasos posteriores
            this.omniApply({ WeatherCheck: result }, true);
        })
        .catch(error => {
            this.isLoading    = false;
            this.hasError     = true;
            this.errorMessage = error?.body?.message
                || 'Error al consultar el pronóstico del tiempo.';
        });
    }

    // --- Getters de estado ---
    get hasData() {
        return this.weatherData !== null && !this.isLoading && !this.hasError;
    }

    // --- Getters de presentación ---
    get displayTemperatura() {
        return Math.round(this.weatherData?.temperatura) + ' °C';
    }

    get displayViento() {
        return this.weatherData?.velocidadViento + ' km/h';
    }

    get displayPrecipitacion() {
        return this.weatherData?.precipitacion + '%';
    }

    get displayFecha() {
        return this._fecha || '—';
    }
}
```

- [ ] **Step 3: Crear `accountWeatherOmni.html`**

```html
<template>
    <lightning-card title="Pronóstico del Tiempo" icon-name="utility:forecast">

        <!-- Fecha consultada (informativa, viene del OmniScript) -->
        <div class="slds-p-horizontal_medium slds-p-top_medium">
            <p class="slds-text-body_small slds-text-color_weak">
                Fecha de instalación: <strong>{displayFecha}</strong>
            </p>
        </div>

        <!-- Estado: cargando -->
        <template if:true={isLoading}>
            <div class="slds-align_absolute-center slds-p-around_large">
                <lightning-spinner
                    alternative-text="Consultando pronóstico..."
                    size="medium">
                </lightning-spinner>
            </div>
        </template>

        <!-- Estado: sin coordenadas -->
        <template if:true={sinCoordenadas}>
            <div class="slds-p-around_medium aviso-coordenadas">
                <lightning-icon icon-name="utility:location" size="small"></lightning-icon>
                <span class="slds-m-left_small slds-text-body_small">
                    No se encontraron coordenadas de ubicación en el proceso actual.
                    Verificar que <strong>BillingLatitude</strong> y
                    <strong>BillingLongitude</strong> estén presentes en el JSON.
                </span>
            </div>
        </template>

        <!-- Estado: error -->
        <template if:true={hasError}>
            <div class="slds-p-around_medium">
                <lightning-icon icon-name="utility:error" variant="error" size="small">
                </lightning-icon>
                <span class="slds-m-left_small slds-text-color_error slds-text-body_small">
                    {errorMessage}
                </span>
                <div class="slds-m-top_small">
                    <lightning-button
                        label="Reintentar"
                        variant="neutral"
                        onclick={handleReintentar}>
                    </lightning-button>
                </div>
            </div>
        </template>

        <!-- Estado: datos disponibles -->
        <template if:true={hasData}>
            <div class="slds-p-around_medium">

                <!-- Badge: condición adversa -->
                <template if:true={weatherData.esAdverso}>
                    <div class="badge-adverso slds-m-bottom_small">
                        <lightning-icon icon-name="utility:warning" size="x-small" variant="warning">
                        </lightning-icon>
                        <span class="slds-m-left_x-small">CONDICION ADVERSA — No agendar cita técnica</span>
                    </div>
                    <p class="motivo-text slds-m-bottom_medium">{weatherData.motivo}</p>
                </template>

                <!-- Badge: condición normal -->
                <template if:false={weatherData.esAdverso}>
                    <div class="badge-normal slds-m-bottom_medium">
                        <lightning-icon icon-name="utility:check" size="x-small"></lightning-icon>
                        <span class="slds-m-left_x-small">Condiciones aptas — Agendar cita técnica</span>
                    </div>
                </template>

                <!-- Temperatura principal -->
                <div class="temperatura-main">
                    <span class="temp-valor">{displayTemperatura}</span>
                </div>

                <!-- Detalles: viento y precipitación -->
                <div class="weather-details slds-grid slds-wrap slds-gutters_small slds-m-top_medium">
                    <div class="slds-col slds-size_1-of-2 detail-item">
                        <lightning-icon icon-name="utility:journey" size="x-small"></lightning-icon>
                        <span>Viento: <strong>{displayViento}</strong></span>
                    </div>
                    <div class="slds-col slds-size_1-of-2 detail-item">
                        <lightning-icon icon-name="utility:rain" size="x-small"></lightning-icon>
                        <span>Lluvia: <strong>{displayPrecipitacion}</strong></span>
                    </div>
                </div>

            </div>
        </template>

    </lightning-card>
</template>
```

- [ ] **Step 4: Crear `accountWeatherOmni.css`**

Copiar exactamente los estilos de `accountWeather.css` (son los mismos badges y clases):

```css
/* Badge: condición adversa — fondo rojo claro */
.badge-adverso {
    display: flex;
    align-items: center;
    background-color: #fce4e4;
    border: 1px solid #e74c3c;
    border-radius: 4px;
    padding: 0.5rem 0.75rem;
    color: #c0392b;
    font-weight: 700;
    font-size: 0.875rem;
}

/* Badge: condición normal — fondo verde claro */
.badge-normal {
    display: flex;
    align-items: center;
    background-color: #e6f4ea;
    border: 1px solid #27ae60;
    border-radius: 4px;
    padding: 0.5rem 0.75rem;
    color: #1e8449;
    font-weight: 600;
    font-size: 0.875rem;
}

/* Texto descriptivo del motivo adverso */
.motivo-text {
    color: #c0392b;
    font-size: 0.8125rem;
    margin-top: 0.3rem;
    padding-left: 0.25rem;
}

/* Temperatura grande centrada */
.temperatura-main {
    display: flex;
    align-items: flex-end;
    margin-top: 0.75rem;
}

.temp-valor {
    font-size: 3rem;
    font-weight: 700;
    color: #0176d3;
    line-height: 1;
}

/* Grilla de detalles (viento, lluvia) */
.weather-details {
    border-top: 1px solid #e0e0e0;
    padding-top: 0.75rem;
}

.detail-item {
    display: flex;
    align-items: center;
    gap: 0.4rem;
    padding: 0.2rem 0;
    font-size: 0.875rem;
    color: #3e3e3c;
}

/* Aviso de coordenadas faltantes */
.aviso-coordenadas {
    display: flex;
    align-items: flex-start;
    background-color: #fef3c7;
    border: 1px solid #f59e0b;
    border-radius: 4px;
    color: #92400e;
}
```

- [ ] **Step 5: Deploy del LWC completo**

```bash
sf project deploy start \
  --source-dir force-app/main/default/lwc/accountWeatherOmni
```

Resultado esperado: `Deploy Succeeded`

- [ ] **Step 6: Commit**

```bash
git add force-app/main/default/lwc/accountWeatherOmni/
git commit -m "feat: crear LWC accountWeatherOmni para integración con OmniScript"
```

---

## Task 3: Configuración en OmniScript Designer (manual, en la org)

> Esta tarea se realiza en la interfaz de Salesforce, no en código.

- [ ] **Step 1: Abrir el OmniScript**

Ir a: **Setup → OmniStudio → OmniScript** → buscar el OmniScript `Internet / SalesFlow` → abrir en Designer.

- [ ] **Step 2: Agregar un nuevo paso de tipo "Custom LWC"**

1. En el árbol de pasos, posicionarse después del paso donde el agente ingresa `InstallDate`
2. Arrastrar un elemento **"Custom LWC"** al flujo
3. En la propiedad **"LWC Component Name"**: ingresar `accountWeatherOmni`
4. Asegurarse que el **Nombre de paso** sea descriptivo (ej: `WeatherCheck`)

- [ ] **Step 3: Activar y previsualizar — escenario ClienteExistente**

1. Guardar y Activar el OmniScript
2. Previsualizar el flujo con un DNI de cliente existente (que tenga `BillingLatitude`/`BillingLongitude` en su Account)
3. Navegar hasta el paso del clima
4. Verificar que el componente carga automáticamente y muestra el pronóstico
5. Abrir las DevTools del browser → revisar el JSON del OmniScript → confirmar que `WeatherCheck` aparece con `esAdverso`, `temperatura`, etc.

- [ ] **Step 4: Previsualizar — escenario ClienteNuevo/NotFound**

1. Previsualizar con un DNI que no existe en la org (para forzar el flujo de creación)
2. Completar los pasos de creación (`StepCreacion`)
3. Navegar hasta el paso del clima
4. Verificar que el componente lee `BillingLatitude`/`BillingLongitude` de la raíz del JSON

- [ ] **Step 5: Verificar criterios de aceptación**

- [ ] El componente muestra pronóstico correcto para ClienteExistente
- [ ] El componente muestra pronóstico correcto para ClienteNuevo/NotFound
- [ ] `WeatherCheck` aparece en el JSON del OmniScript tras la consulta
- [ ] Si no hay coordenadas, aparece aviso amarillo (no error rojo)
- [ ] El LWC `accountWeather` en Record Pages de Account sigue funcionando igual (sin regresiones)

---

## Notas de troubleshooting

**"Cannot read properties of undefined (reading 'omniscriptBaseMixin')"**
→ El namespace del paquete en la org puede ser `omnistudio` en lugar de `vlocity_cmt`. Cambiar el import en `accountWeatherOmni.js`:
```javascript
// Vlocity managed package:
import { OmniscriptBaseMixin } from 'vlocity_cmt/omniscriptBaseMixin';
// OmniStudio nativo (post Spring '23):
import { OmniscriptBaseMixin } from 'omnistudio/omniscriptBaseMixin';
```

**`this.omniJsonData` retorna `undefined`**
→ El componente no está siendo usado dentro de un OmniScript. En preview de Record Page o App Page, `omniJsonData` no está disponible — esto es esperado.

**`WeatherCheck` no aparece en el JSON del OmniScript**
→ Verificar que `omniApply` se está llamando con el resultado correcto. Añadir `console.log('omniApply result:', result)` antes del `omniApply` para depurar.

**Tests fallan con "No se encontró configuración activa en API_Configuration__mdt"**
→ El registro `TomorrowIO` del Custom Metadata no existe en la org o tiene `IsActive__c = false`. Verificar con: Setup → Custom Metadata Types → API_Configuration → Manage Records.
