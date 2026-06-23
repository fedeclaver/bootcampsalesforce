# Contexto de Desarrollo — Org tecostat / Proyecto weatherContact

> Documento de referencia para sesiones futuras de desarrollo con Claude Code.
> Ultima actualizacion: 2026-06-23

---

## 1. Datos de la Org

| Dato | Valor |
|---|---|
| Alias | `tecostat` |
| Tipo | Sandbox |
| Empresa | Telecom Argentina (telco) |
| Usuario | `cfclaveraraoz@personal.com.ar.tecostat` |
| API Version | 62.0 |
| DevOps | Copado (pipelines, user stories, git) |
| Escala | ~12.500 clases Apex, 507 triggers, +500 objetos custom |

### Estado del sandbox

**CRITICO:** El 86% de las clases custom no compilan (`IsValid = false`) por desincronizacion con produccion. Esto afecta tests y deploys. Al desarrollar:
- Las clases del proyecto `weatherContact` SI compilan y funcionan
- Las clases de la org (Agentforce, bots, etc.) NO compilan en este sandbox
- Usar `--ignore-conflicts` al deployar si hay conflictos con metadata de la org

---

## 2. Proyecto Local — Estructura del Repo

```
weatherContact/
├── force-app/main/default/
│   ├── classes/                    # Apex classes
│   │   ├── WeatherService.cls              # Servicio central de clima (Tomorrow.io)
│   │   ├── GeocodeService.cls              # Geocodificacion (Google Maps API)
│   │   ├── GeoreferenciaService.cls        # API Georef datos.gob.ar (provincias/localidades)
│   │   ├── GeoreferenciaCallable.cls       # Wrapper Callable para OmniScript
│   │   ├── AccountWeatherController.cls    # Controller para Account weather (LWC + OmniScript)
│   │   ├── WeatherController.cls           # Controller para Contact weather (LWC)
│   │   ├── IncidentController.cls          # Controller REST de incidentes (Agentforce + Yoizen)
│   │   ├── crearTareaController.cls        # Controller para gestor de tareas
│   │   ├── SwapiController.cls             # Controller Star Wars API (ejercicio)
│   │   ├── ContactSwapiController.cls      # Controller contactos + SWAPI
│   │   └── *_Test.cls                      # Tests unitarios
│   ├── lwc/                        # Lightning Web Components
│   │   ├── accountWeather/                 # Clima en Record Page de Account
│   │   ├── contactWeather/                 # Clima en Record Page de Contact
│   │   ├── gestorTareas/                   # Gestor de tareas (CRUD)
│   │   ├── dataTableTareas/                # DataTable para tareas
│   │   ├── paymentScreen/                  # Pantalla de pago (OmniScript, mock)
│   │   ├── paymentReceipt/                 # Comprobante de pago (OmniScript)
│   │   ├── swapiContactForm/              # Formulario SWAPI + contactos
│   │   ├── omniscriptBaseMixin/            # Mixin local para OmniScript
│   │   └── omniDebug/                      # Debug de JSON OmniScript
│   ├── customMetadata/             # Custom Metadata records
│   │   ├── API_Configuration.TomorrowIO.md-meta.xml
│   │   ├── API_Configuration.GoogleGeocoding.md-meta.xml
│   │   └── Weather_Config.Default.md-meta.xml
│   ├── remoteSiteSettings/         # Remote Site Settings
│   │   ├── TomorrowIO.remoteSite-meta.xml
│   │   ├── GoogleGeocoding.remoteSite-meta.xml
│   │   ├── GeoreferenciaAPI.remoteSite-meta.xml
│   │   ├── OpenWeatherMap.remoteSite-meta.xml
│   │   └── SwapiInfo.remoteSite-meta.xml
│   ├── flexipages/                 # Lightning Pages
│   ├── flows/                      # Flows
│   │   └── Cancelar_Cambio_De_Plan.flow-meta.xml
│   └── omniSupervisorConfigs/
├── docs/                           # Documentacion del proyecto
├── scripts/                        # Scripts utilitarios
└── sfdx-project.json               # Config del proyecto (API v62.0)
```

---

## 3. APIs Externas Integradas

| API | Servicio | Config | Remote Site | Uso |
|---|---|---|---|---|
| Tomorrow.io v4 | Pronostico climatico | `API_Configuration__mdt` (TomorrowIO) | `TomorrowIO` | Weather forecast por coordenadas |
| Google Geocoding | Geocodificacion | `API_Configuration__mdt` (GoogleGeocoding) | `GoogleGeocoding` | Direccion → lat/lng |
| Georef Argentina | datos.gob.ar | Hardcoded en clase | `GeoreferenciaAPI` | Provincias y localidades de Argentina |
| OpenWeatherMap | Clima (legacy) | `Weather_Config__mdt` (Default) | `OpenWeatherMap` | Clima por ciudad (contactos) |
| SWAPI | Star Wars API | Hardcoded | `SwapiInfo` | Ejercicio/practica |
| iTracker | Tickets de incidentes | `ConexionesVisorIncidentes__c` | N/A (custom setting) | Envio de incidentes desde Salesforce |
| Yoizen | Bot externo | `ConexionesVisorIncidentes__c` | N/A | Bot de atencion al cliente |

### Custom Metadata Type: `API_Configuration__mdt`

Patron centralizado para configuracion de APIs:

| Campo | Tipo | Descripcion |
|---|---|---|
| `Service__c` | Text | Nombre del servicio (ej: 'TomorrowIO') |
| `API_Key__c` | Text | Clave de la API |
| `Endpoint__c` | Text(255) | URL base del endpoint |
| `IsActive__c` | Checkbox | Permite desactivar sin deploy |

---

## 4. Patrones de Codigo del Proyecto

### 4.1 Service Layer

Las clases de servicio encapsulan logica de negocio y callouts:

```
WeatherService.cls
├── obtenerPronostico(direccion, fecha) → geocodifica + consulta Tomorrow.io
├── obtenerPronosticoPorCoordenadas(lat, lng, fecha) → consulta directa
├── obtenerConfiguracion(servicio) → lee API_Configuration__mdt
├── realizarCallout(url) → HTTP GET con timeout 10s
└── parsearRespuesta(json, fecha) → extrae datos del dia solicitado

GeocodeService.cls
└── obtenerCoordenadas(direccion) → Google Maps → {latitud, longitud}

GeoreferenciaService.cls
├── getProvincias() → lista de provincias argentinas
└── getLocalidades(provinciaId) → localidades de una provincia
```

### 4.2 Controller Layer

Controllers exponen metodos a LWC (`@AuraEnabled`) y OmniScript (`System.Callable`):

```
AccountWeatherController.cls (implements System.Callable)
├── call(action, args) → dispatcher para OmniScript/IP
├── getWeatherByAccountId(accountId, fecha) → @AuraEnabled, lee coords de Account
└── getWeatherByCoordinates(lat, lng, fecha) → @AuraEnabled, coords directas

WeatherController.cls
└── getWeatherByContactId(contactId) → @AuraEnabled(cacheable=true), lee ciudad de Contact
```

### 4.3 Excepciones Custom

Cada servicio tiene su excepcion tipada:
- `WeatherService.WeatherException`
- `GeocodeService.GeocodeException`

Los controllers las capturan y relanzan como `AuraHandledException` para LWC, o como mapa `{error: true, mensaje: '...'}` para OmniScript (via Callable).

### 4.4 OmniScript Integration

El namespace de OmniScript en esta org es **`vlocity_cmt`** (NO `omnistudio`).

```javascript
// Import del mixin
import { OmniscriptBaseMixin } from 'vlocity_cmt/omniscriptBaseMixin';

// Clase del componente
export default class MiComponente extends OmniscriptBaseMixin(LightningElement) {
    connectedCallback() {
        const data = this.omniJsonData; // Leer JSON del OmniScript
    }
    guardarResultado(resultado) {
        this.omniApply({ MiResultado: resultado }, true); // Escribir al JSON
    }
}
```

Reglas clave:
- `bStandalone: false` en el Designer
- Doble mixin si usa NavigationMixin: `NavigationMixin(OmniscriptBaseMixin(LightningElement))`
- El componente se registra en el Designer como "Custom LWC"

### 4.5 Callable Pattern (OmniScript ↔ Apex)

Para Integration Procedures y DataRaptor que necesitan invocar Apex:

```java
public class MiController implements System.Callable {
    public Object call(String action, Map<String, Object> args) {
        if (action == 'miAccion') {
            // logica
            return resultado;
        }
        throw new AuraHandledException('Accion no reconocida: ' + action);
    }
}
```

---

## 5. Comandos de Deploy y Testing

### Deploy

```bash
# Deploy de una clase o LWC
sf project deploy start --source-dir force-app/main/default/classes/MiClase.cls --target-org tecostat

# Deploy con ignore conflicts (cuando la version local es correcta)
sf project deploy start --source-dir force-app/main/default/lwc/miComponente --ignore-conflicts --target-org tecostat

# Deploy de multiples archivos
sf project deploy start \
  --source-dir force-app/main/default/classes/MiClase.cls \
  --source-dir force-app/main/default/classes/MiClase.cls-meta.xml \
  --target-org tecostat
```

### Tests

```bash
# Correr una clase de test
sf apex run test --class-names MiClase_Test --result-format human --synchronous --target-org tecostat

# Correr todos los tests locales
sf apex run test --test-level RunLocalTests --result-format human --target-org tecostat
```

### Queries utiles

```bash
# Ver errores de compilacion de una clase
sf data query --query "SELECT Name, Body FROM ApexClass WHERE Name = 'NombreClase'" \
  --target-org tecostat --use-tooling-api

# Verificar si una clase compila
sf data query --query "SELECT Name, IsValid FROM ApexClass WHERE Name = 'NombreClase'" \
  --target-org tecostat --use-tooling-api --result-format human
```

---

## 6. Convenciones del Proyecto

### Naming

| Tipo | Convencion | Ejemplo |
|---|---|---|
| Service class | `NombreService.cls` | `WeatherService.cls` |
| Controller class | `NombreController.cls` | `AccountWeatherController.cls` |
| Test class | `NombreClase_Test.cls` | `WeatherService_Test.cls` |
| LWC | camelCase | `accountWeather`, `contactWeather` |
| Custom Metadata | `Nombre__mdt` | `API_Configuration__mdt` |
| Excepcion custom | `ClaseService.NombreException` | `WeatherService.WeatherException` |

### Idioma

- Codigo: mezcla español/ingles (nombres de metodos en español para servicios locales, ingles para patrones standard)
- Comentarios y documentacion: español
- Variables y constantes internas: español (ej: `fechaInstalacion`, `velocidadViento`, `LIMITE_VIENTO_KMH`)
- Clases y metodos publicos: ingles o español segun contexto

### Seguridad

- Usar `with sharing` en todas las clases nuevas
- API Keys en Custom Metadata (`API_Configuration__mdt`), nunca hardcodeadas
- Credenciales de servicios externos en Custom Settings (`ConexionesVisorIncidentes__c`)
- `AuraHandledException` para errores en LWC (no exponer stack traces)

---

## 7. Paquetes Instalados (Managed)

| Paquete | Namespace | Uso |
|---|---|---|
| Vlocity / OmniStudio | `vlocity_cmt` | OmniScripts, Integration Procedures, DataRaptor, catalogo de productos |
| Copado | `copado__` | CI/CD, pipelines, user stories |
| AMCV2 | `AMCV2__` | Field Service scheduling |
| FSL | `FSL__` | Field Service Lightning (includes DispatcherCopilot) |
| Marketing Cloud Connector | `et4ae5__` | Envio de comunicaciones |
| Code Builder | `CodeBuilder__` | IDE web |

---

## 8. Objetos Custom Relevantes

| Objeto | Descripcion |
|---|---|
| `Incidente__c` | Incidentes de atencion al cliente (integrado con iTracker y Agentforce) |
| `Address2__c` | Domicilios (custom, paralelo al estandar) |
| `Account_x_Address2__c` | Relacion cuenta-domicilio |
| `ActivacionBotVisorIncidentes__c` | Custom Setting: activacion del bot Yoizen |
| `ConexionesVisorIncidentes__c` | Custom Setting: credenciales y endpoints |
| `API_Configuration__mdt` | Custom Metadata: configuracion de APIs externas |
| `Weather_Config__mdt` | Custom Metadata: config de OpenWeatherMap (legacy) |
| `Bot_CasuisticsMetadata__mdt` | Custom Metadata: config del Bot Mi Personal |

---

## 9. IA en la Org

Ver documento completo: `docs/tecostat-ia-features.md`

Resumen:
- **Agentforce**: `TecoAgentUnifiedInvoker`, `FAN_AgentforceCRM`, `FSLN_AgentforceBookingService`, `FSLN_AgentforceDispatchService`, `FSLN_DiagnosticoVecinosAgentforce`
- **Bot Mi Personal**: 3 Flows + 5 clases de casuisticas (`CasuisticsHandlerBot`, etc.)
- **Yoizen Bot**: integracion REST en `IncidentController.cls`
- **Einstein/Vlocity**: `EinsteinStrategyService`, `RecommendedProductsController` (managed)
- **FSL Copilot**: `DispatcherCopilot` (la unica clase AI que compila en el sandbox)

Ver analisis de buenas practicas: `docs/tecostat-ia-analisis-buenas-practicas.md`

---

## 10. Reglas para Claude Code

1. **No realizar cambios sin consultar** (instruccion del usuario en CLAUDE.md)
2. Deployar con `sf project deploy start --source-dir <path> --target-org tecostat`
3. Usar `--ignore-conflicts` solo cuando se confirme que la version local es correcta
4. Toda nueva clase debe usar `with sharing`
5. API Keys siempre en Custom Metadata, nunca hardcodeadas
6. Tests con mocks HTTP (`HttpCalloutMock`) para clases que hacen callouts
7. Commit messages en formato: `tipo: descripcion en español`
   - tipos: `feat`, `fix`, `docs`, `chore`, `refactor`, `test`
8. Branch principal: `main` (para PRs), branch de trabajo: `master`
