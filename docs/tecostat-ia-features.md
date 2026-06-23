# Funcionalidades de IA en la Org tecostat

> Analisis completo de toda la org via Tooling API (no solo el repo local).
> Fecha de relevamiento: 2026-06-23

## Resumen

La org tiene **4 grandes areas** de IA/agentes:

1. **Agentforce** - Multiples agentes para incidentes, CRM, Field Service y diagnostico
2. **Bot Mi Personal** - Bot conversacional propio (Salesforce Bot + casuisticas)
3. **Yoizen Bot** - Bot externo de atencion al cliente
4. **Einstein/Vlocity** - Servicios de estrategia y recomendaciones (paquete managed)

### Inventario de Clases

| Clase | Namespace | Lineas | IsValid | Area |
|---|---|---|---|---|
| `TecoAgentUnifiedInvoker` | custom | 6.915 | false | Agentforce - Incidentes |
| `FAN_AgentforceCRM` | custom | 19.166 | false | Agentforce - CRM Unificado |
| `FAN_AgentforceCRM_DTO` | custom | 1.225 | false | Agentforce - CRM DTO |
| `FSLN_AgentforceBookingService` | custom | 6.916 | false | Agentforce - Field Service |
| `FSLN_AgentforceDispatchService` | custom | 3.386 | false | Agentforce - Field Service |
| `FSLN_DiagnosticoVecinosAgentforce` | custom | 14.702 | false | Agentforce - Diagnostico |
| `FSLN_DiagnosticAgentforceDetialResponse` | custom | 20.914 | false | Agentforce - Diagnostico |
| `DgtAgentForceAdapter` | custom | 1.281 | false | Agentforce - Validaciones |
| `DgtAgentForceRequest` | custom | 142 | false | Agentforce - Validaciones |
| `CasuisticsHandlerBot` | custom | 22.970 | false | Bot Mi Personal |
| `CasuisticsIndentifierUtilBot` | custom | 24.126 | false | Bot Mi Personal |
| `CasuisticsConnectionUtilBot` | custom | 10.653 | false | Bot Mi Personal |
| `CheckBusinessHoursBot` | custom | 1.848 | false | Bot Mi Personal |
| `ConstantsBot` | custom | 5.285 | false | Bot Mi Personal |
| `EinsteinStrategyService` | vlocity_cmt | 5.148 | false | Einstein/Vlocity |
| `B2BQuickQuoteEinsteinController` | vlocity_cmt | 1.561 | false | Einstein/Vlocity |
| `ChatBotDisplayController` | vlocity_cmt | 1.598 | false | Einstein/Vlocity |
| `RecommendedProductsController` | vlocity_cmt | 2.652 | false | Einstein/Vlocity |
| `DispatcherCopilot` | FSL | 18.847 | **true** | FSL Copilot |
| `ut_DispatcherCopilot` | FSL | 2.527 | false | FSL Copilot (test) |
| `AgentUtils` | custom | 1.807 | false | Utilidades |
| `gl_AgentWorkUtils` | custom | 1.138 | false | Utilidades |

---

## 1. Agentforce — Agentes de IA

Agentforce es la plataforma de agentes de IA de Salesforce. En esta org hay **multiples implementaciones** organizadas por dominio.

### 1.1 Incidentes — `TecoAgentUnifiedInvoker`

Dispatcher centralizado con un unico `@InvocableMethod` que rutea por accion:

| Accion | Descripcion |
|---|---|
| `CREATE_INCIDENTS_BY_ASSET_IDS` | Crea Incidente__c por Asset, marca `CreatedByAgentforce__c = true` |
| `GET_INCIDENTS_BY_ASSET_IDS` | Retorna incidentes abiertos por Asset |
| `RETRIEVE_BY_ASSET_IDS` | Crea con logica completa (DNI, coordenadas, comentarios del agente) |

Delega a `IncidentController` (metodos `createIncidentesByIdsForAgent`, `getIncidentesByIdsForAgent`, `retrieveIncidentesByIdsForAgent`).

Retorna `IncidenteWrapper` con `RichLink` para mostrar en la UI del agente (recordId, url, numero iTracker, estado, tooltip).

### 1.2 CRM Unificado — `FAN_AgentforceCRM`

`@InvocableMethod` label: **"FAN Asistente de Gestion"** — Entry point unificado que rutea por `target`:

| Target (canonical) | Descripcion |
|---|---|
| `assetValidation` | Validacion de assets (incidentes, ordenes pendientes) |
| `customerValidations` | Validaciones de cliente (getCaproOrder) |
| `accountDunning` | Gestion de morosidad |
| `newagevalidation` | Validaciones NewAge |
| `ifs_s218` | Integracion IFS S218 |
| `diagnostician` | Diagnostico tecnico |
| `incidenteoperations` | Operaciones sobre incidentes |

Usa `FAN_AgentforceCRM_DTO` para normalizar input/output entre servicios.

### 1.3 Field Service — Booking & Dispatch

| Clase | @InvocableMethod | Descripcion |
|---|---|---|
| `FSLN_AgentforceBookingService` | "Get Available Time Slots" | Busca slots disponibles para ServiceAppointment usando FSL Scheduling Policy ("Customer First") y OperatingHours |
| `FSLN_AgentforceDispatchService` | "Confirm SA & Dispatch" | Confirma cita, setea ArrivalWindow, encola el schedule via Queueable (`FLSN_ScheduleSAJob`) |

### 1.4 Diagnostico de Vecinos (CODI) — `FSLN_DiagnosticoVecinosAgentforce`

Agente "CODI Vecinos" que:
1. Arma contexto desde ServiceAppointment/WorkOrder/WOLI (tecnologia HFC o FTTH)
2. Llama API "Diagnostic" (MuleSoft) para resolver `componentId`
3. Llama API "Vecinos" (MuleSoft/3scale) para obtener diagnostico de red vecinal
4. Retorna resultados con severidad: CRITICA / ADVERTENCIA / NULA / ERROR

Conectividad:
- Named Credential: `FSLN_MuleApiDiagnosticCredential`
- Named Credential Vecinos: `FSLN_MuleApiDiagnosticCredentialVecinos`
- Token IDP: `FSLN_TokenVecinosAgentForce`
- Custom Metadata: `FSLN_Integration_Endpoint__mdt`

### 1.5 Diagnostico Detallado — `FSLN_DiagnosticAgentforceDetialResponse`

Clase de respuesta detallada para el agente de diagnostico. La mas grande de todas las clases de Agentforce (20.914 lineas).

### 1.6 Adapter para Validaciones — `DgtAgentForceAdapter`

Adapter pattern que recibe un request de Agentforce (`serviceReference`, `serviceType`, `mode`) y lo convierte a `DgtValidationContext` para el sistema de validaciones de diagnostico (`DgtAdapter`).

### 1.7 Campos Custom para Agentforce en `Incidente__c`

| Campo | Tipo | Uso |
|---|---|---|
| `CreatedByAgentforce__c` | Boolean | Marca si el incidente fue creado por el agente AI |
| `ProcessedByAgentforce__c` | Boolean | Marca si ya fue enviado a iTracker |
| `FilesUploadedByAgent__c` | Boolean | Indica que el agente subio archivos |
| `Agente_de_Atencion__c` | Lookup(User) | Usuario/agente que atendio |

### 1.8 Flujo automatico Agentforce → iTracker

```
Agentforce crea Incidente__c (CreatedByAgentforce__c = true)
    ↓
Agente sube archivos (FilesUploadedByAgent__c = true)
    ↓ CDC Event
getDataAndCallItracker() verifica 3 flags
    ↓
makeFutureItrackerCallout() @future(callout=true)
    ↓ OAuth Bearer (auto-renewal si 401/403)
iTracker (sistema externo de tickets)
    ↓
ProcessedByAgentforce__c = true
```

---

## 2. Bot Mi Personal — Bot Conversacional Salesforce

### Flows del Bot

| Flow | Descripcion |
|---|---|
| `Bot_Mi_Personal_Flow_Handler` | Handler principal del bot conversacional |
| `Route_to_Bot_Mi_Personal_Flow` | Ruteo de conversaciones al bot |
| `Bot_Mi_Personal_Flow_Validacion_Account` | Validacion de cuenta del cliente en el bot |

### Clases de Casuisticas del Bot

| Clase | Lineas | Descripcion |
|---|---|---|
| `CasuisticsHandlerBot` | 22.970 | Controlador principal invocado desde el Flow. Llama conexiones, identifica casuisticas, popula variables de respuesta del bot. `@InvocableMethod(label='Casuistics Handler')` |
| `CasuisticsIndentifierUtilBot` | 24.126 | Identificador de escenarios aplicables al caso del cliente |
| `CasuisticsConnectionUtilBot` | 10.653 | Utilidades de conexion (getPlanDetail, getBillings, getAccountStatus) |
| `CheckBusinessHoursBot` | 1.848 | Verifica horarios de atencion para el bot |
| `ConstantsBot` | 5.285 | Constantes y enums del bot (metodos, respuestas) |

### Custom Objects del Bot

| Objeto | Descripcion |
|---|---|
| `Bot_CasuisticsMetadata__mdt` | Custom Metadata con configuracion de casuisticas del bot |
| `ChargeCodeBot__c` | Codigos de cargo especificos del bot |

### Funcionalidades del Bot

El bot maneja casuisticas de facturacion y pagos:
- Pago duplicado (verificacion de `saldoPorTipoBalance`)
- Fuera de termino de pago
- Intereses por mora
- Cambio de plan (factura anterior vs actual)
- Promociones (obtener/actualizar)

---

## 3. Yoizen Bot — Bot Externo

**Archivo local:** `force-app/main/default/classes/IncidentController.cls`

Yoizen es una plataforma argentina de bots conversacionales. La integracion permite:
- Gestionar settings de activacion del bot (`ActivacionBotVisorIncidentes__c`)
- Consultar estado del bot por funcionalidad
- Obtener endpoint del bot para redirects

### Custom Settings

| Setting | Campos clave |
|---|---|
| `ActivacionBotVisorIncidentes__c` | Name, Codigo_de_Funcionalidad__c, NumeroDeActivacion__c |
| `ConexionesVisorIncidentes__c` | YoizenEndpoint__c, ItrackerEndpoint__c, ItrackerAuth*, ItrackerClient* |

### Metodos REST/LWC

| Metodo | Tipo | Descripcion |
|---|---|---|
| `handleYoizenBotSettings()` | REST POST | Upsert masivo de settings del bot |
| `getYoizenBotStatus(funcionalidad)` | @AuraEnabled | Estado de activacion por funcionalidad |
| `fetchYoizenEndpoint()` | @AuraEnabled | URL del endpoint Yoizen |

---

## 4. Einstein / Vlocity — Managed Packages

### EinsteinStrategyService (vlocity_cmt)

Clase managed del paquete Vlocity que implementa `System.Callable` y `VlocityOpenInterface`. Integra Einstein con los procesos de venta de Vlocity (catalogo de productos, estrategias de recomendacion).

### Otros del paquete Vlocity

| Clase | Namespace | Descripcion |
|---|---|---|
| `B2BQuickQuoteEinsteinController` | vlocity_cmt | Cotizaciones rapidas B2B con Einstein |
| `ChatBotDisplayController` | vlocity_cmt | Controlador de display para chatbot de Vlocity |
| `RecommendedProductsController` | vlocity_cmt | Recomendaciones de productos |

### FSL (Field Service Lightning)

| Clase | Namespace | Descripcion |
|---|---|---|
| `DispatcherCopilot` | FSL | Copiloto para despachadores de Field Service (18.847 lineas, **IsValid: true** — la unica clase AI valida en el sandbox) |
| `ut_DispatcherCopilot` | FSL | Test del Copilot (IsValid: false) |

---

## 5. Utilidades de Soporte

| Clase | Lineas | Descripcion |
|---|---|---|
| `AgentUtils` | 1.807 | Utilidades genericas para agentes |
| `gl_AgentWorkUtils` | 1.138 | Utilidades de trabajo de agente (Omni-Channel) |

---

## 6. Flow para Agentforce

**Archivo local:** `force-app/main/default/flows/Cancelar_Cambio_De_Plan.flow-meta.xml`

Flow Screen que cancela cambios de plan. Verifica estado del Case ("Posdatada" / "En espera de ejecucion"), cancela GSOs pendientes, actualiza Case a "Recuperado". Expuesto como accion invocable para Agentforce.

---

## 7. Diagrama de Arquitectura IA

```
                    ┌──────────────────────────────────────────────────┐
                    │              AGENTFORCE (Salesforce AI)           │
                    │                                                  │
                    │  ┌──────────────┐  ┌───────────────────────────┐ │
                    │  │ TecoAgent    │  │ FAN_AgentforceCRM         │ │
                    │  │ Unified      │  │ "FAN Asistente de Gestion"│ │
                    │  │ Invoker      │  │ (Asset, Customer, Dunning,│ │
                    │  │ (Incidentes) │  │  Diagnostician, IFS)      │ │
                    │  └──────┬───────┘  └────────────┬──────────────┘ │
                    │         │                       │                │
                    │  ┌──────┴───────┐  ┌────────────┴──────────────┐ │
                    │  │ FSLN_Booking │  │ FSLN_Diagnostico          │ │
                    │  │ Service      │  │ VecinosAgentforce         │ │
                    │  │ (Time Slots) │  │ (CODI → MuleSoft)         │ │
                    │  └──────┬───────┘  └────────────┬──────────────┘ │
                    │         │                       │                │
                    │  ┌──────┴───────┐  ┌────────────┴──────────────┐ │
                    │  │ FSLN_Dispatch│  │ DgtAgentForce             │ │
                    │  │ Service      │  │ Adapter                   │ │
                    │  │ (Confirm SA) │  │ (Validaciones)            │ │
                    │  └──────────────┘  └───────────────────────────┘ │
                    └──────────────────────┬───────────────────────────┘
                                           │
          ┌────────────┐    @Invocable     │     REST POST
          │ Bot Mi      │───────────────────┤←──────────────── Yoizen Bot
          │ Personal    │  Casuistics       │
          │ (SF Bot)    │  HandlerBot       │
          └────────────┘                    │
                                           ↓
                              ┌──────────────────────┐
                              │   IncidentController  │──→ iTracker
                              │   (Apex REST + LWC)   │    (OAuth)
                              └──────────────────────┘
                                           │
                    ┌──────────────────────┬┴──────────────────────┐
                    │                      │                       │
              FSL Copilot          Vlocity Einstein         Incidente__c
              (Dispatcher)         (Strategy,               (3 campos
                                    Recommendations,         Agentforce)
                                    QuickQuote)
```

---

## 8. Estado de Compilacion en Sandbox

> **Importante:** Casi todas las clases custom de Agentforce tienen `IsValid = false` (no compilan en el sandbox tecostat). Esto se alinea con el problema critico #1 del reporte de errores (`tecostat-errores.md`): el 86% de las clases custom no compilan por desincronizacion con produccion.

La unica clase de IA que compila es `DispatcherCopilot` (paquete FSL managed). Los agentes de Agentforce **no funcionan en este sandbox** pero probablemente si funcionan en produccion donde las dependencias estan completas.
