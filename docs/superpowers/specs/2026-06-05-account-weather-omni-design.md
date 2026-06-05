# Design: accountWeatherOmni — Integración climática en OmniScript

**Fecha:** 2026-06-05
**Estado:** Aprobado

---

## Contexto

El proyecto ya cuenta con:
- `AccountWeatherController.cls` — lee coordenadas de Account via SOQL y consulta Tomorrow.io
- `accountWeather` LWC — muestra el pronóstico en páginas de registro de Account

Se requiere exponer la misma funcionalidad dentro de un **OmniScript existente** (tipo `Internet / SalesFlow`), donde las coordenadas ya están disponibles en el JSON del OmniScript, y el resultado debe guardarse en dicho JSON para que pasos posteriores decidan si agendar una cita técnica.

---

## Escenarios del OmniScript

### ClienteExistente (`IPSearchDNIErrorNotFound = "OK"`)
```
ClienteExistente.Account.Id              → accountId (referencia, no se usa en Apex)
ClienteExistente.Account.BillingLatitude → latitud
ClienteExistente.Account.BillingLongitude → longitud
InstallDate                              → fecha de instalación
```

### ClienteNuevo / NotFound (`IPSearchDNIErrorNotFound = "Account NOT FOUND"`)
```
BillingLatitude   (raíz del JSON)  → latitud
BillingLongitude  (raíz del JSON)  → longitud
InstallDate                        → fecha de instalación
```

---

## Arquitectura

```
OmniScript JSON (InstallDate, coordenadas)
        │
        ▼
[accountWeatherOmni LWC]
  - OmniscriptBaseMixin(LightningElement)
  - connectedCallback: extrae lat/lng + InstallDate de omniJsonData
  - auto-consulta al cargar (sin botón)
  - muestra pronóstico al agente
        │
        ▼
[AccountWeatherController.getWeatherByCoordinates(lat, lng, fecha)]
  - sin SOQL
  - convierte fecha String → Date
  - delega a WeatherService
        │
        ▼
[WeatherService.obtenerPronosticoPorCoordenadas] — sin cambios
        │
        ▼
omniApply({ WeatherCheck: result })
        │
        ▼
Pasos siguientes leen WeatherCheck.esAdverso → decisión cita técnica
```

---

## Cambios por archivo

### 1. `AccountWeatherController.cls` — agregar método

```java
@AuraEnabled(cacheable=false)
public static Map<String, Object> getWeatherByCoordinates(
    Decimal lat, Decimal lng, String fecha)
```

- Valida que lat/lng no sean null
- Convierte `fecha` (String ISO `YYYY-MM-DD`) a `Date` via `Date.valueOf`
- Llama a `WeatherService.obtenerPronosticoPorCoordenadas(lat, lng, fechaDate)`
- Lanza `AuraHandledException` en caso de error
- Sin SOQL (las coordenadas vienen del JSON, no de la DB)

### 2. Nuevo LWC: `accountWeatherOmni`

**Archivos:**
```
force-app/main/default/lwc/accountWeatherOmni/
  accountWeatherOmni.html
  accountWeatherOmni.js
  accountWeatherOmni.js-meta.xml
  accountWeatherOmni.css
```

**JS — puntos clave:**
- `import { OmniscriptBaseMixin } from 'vlocity_cmt/omniscriptBaseMixin'`
- `connectedCallback()`:
  - Detecta escenario leyendo `this.omniJsonData`
  - Extrae lat, lng, fecha (`InstallDate`)
  - Llama a `getWeatherByCoordinates({ lat, lng, fecha })`
- Al recibir resultado:
  - Guarda con `this.omniApply({ WeatherCheck: result }, true)`
  - Renderiza el pronóstico

**Resultado guardado en JSON:**
```json
{
  "WeatherCheck": {
    "esAdverso": true,
    "motivo": "Viento fuerte: 75 km/h",
    "temperatura": 8.5,
    "velocidadViento": 75.0,
    "precipitacion": 60.0
  }
}
```

**HTML — estados:**
- Cargando (spinner)
- Sin coordenadas (aviso)
- Error (mensaje)
- Datos disponibles (badge adverso/normal + temperatura + viento + lluvia)

**js-meta.xml targets:**
- `lightning__AppPage`
- `lightning__RecordPage`

> El componente se agrega al OmniScript desde el Designer como "Custom LWC" referenciando `c:accountWeatherOmni`.

---

## Configuración en OmniScript (en la org, via Designer)

1. Abrir el OmniScript `Internet / SalesFlow`
2. Agregar un paso **Custom LWC**
3. Nombre del componente: `c:accountWeatherOmni`
4. Ubicar el paso después del que captura `InstallDate`
5. En pasos posteriores (o Integration Procedure), leer `WeatherCheck.esAdverso` para la lógica de cita técnica

---

## Archivos sin cambios

- `WeatherService.cls`
- `accountWeather` LWC (Record Page)
- `AccountWeatherController.cls-meta.xml`
- Flows / FlexPages existentes

---

## Criterios de aceptación

- [ ] El componente muestra el pronóstico correcto para ClienteExistente
- [ ] El componente muestra el pronóstico correcto para ClienteNuevo/NotFound
- [ ] `WeatherCheck` aparece en el JSON del OmniScript tras la consulta
- [ ] Si no hay coordenadas, se muestra aviso en lugar de error de Apex
- [ ] El componente existente `accountWeather` sigue funcionando sin cambios en Record Page
