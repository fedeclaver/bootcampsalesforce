# Documento de Entendimiento: Org Salesforce "tecostat"

## 1. Datos Generales

| Atributo | Valor |
|---|---|
| Alias | tecostat |
| Tipo | Sandbox |
| Usuario | cfclaveraraoz@personal.com.ar.tecostat |
| Org ID | 00DgF0000002rt3UAA |

---

## 2. Escala de la Org

| Componente | Cantidad |
|---|---|
| Clases Apex totales | ~12.500 |
| Clases Apex custom (sin namespace) | ~3.564 |
| Triggers Apex | ~507 |
| Objetos custom | +500 |
| Clases del paquete Copado | ~1.802 |
| Clases del paquete AMCV2 | ~7 |

Es una **org enterprise de gran escala**, con anos de desarrollo acumulado.

---

## 3. Industria y Contexto de Negocio

Se trata de una **empresa de telecomunicaciones argentina** (muy probablemente Telecom Argentina / Personal). Esto se infiere por:

- Uso de terminologia telecom: `MSISDN` (identificador de linea movil), `PortIn`/`Portout` (portabilidad numerica), `OTT` (servicios over-the-top)
- Objetos y clases vinculados a productos de telefonia: `Asset`, desconexion, coliving, leasing
- Nomenclatura en espanol con terminos del negocio local: `BancoDomicilio`, `CaplanPosdatado`, `CodigosMotivoAjuste`, `AutorizadoCuenta`
- Prefijo "teco" en el alias de la sandbox (`tecostat` = Telecom Estadisticas / Status)

---

## 4. Paquetes Instalados (Managed Packages)

### 4.1 Copado (`copado__`)
- **~1.802 clases**
- Plataforma de **DevOps y CI/CD** para Salesforce
- Gestiona: pipelines de deployment, user stories, sprints, git repositories, compliance, testing
- Objetos propios: `copado__Deployment__c`, `copado__Pipeline__c`, `copado__User_Story__c`, `copado__Result__c`, `copado__Environment__c`, entre muchos otros
- Indica que el equipo usa Copado como herramienta de release management

### 4.2 AMCV2 — Advanced Map & Calendar V2 (`AMCV2__`)
- Paquete de **scheduling y optimizacion de campo** (Field Service)
- Objetos: `AMC_Job__c`, `AMC_Insights__c`, `AMC_Job_Territory__c`, prioridades de respuesta y agendamiento
- Usado para gestionar turnos de tecnico, rutas y territorios de servicio

### 4.3 Code Builder (`CodeBuilder__`)
- IDE web de Salesforce
- Objetos: `CodeBuilder__Workspace__c`, `CodeBuilder__SessionData__c`

---

## 5. Dominios Funcionales

### 5.1 Gestion de Activos (Assets)
El dominio mas desarrollado. Modela los **servicios contratados por el cliente**.

Clases clave:
- `AssetService` / `AssetServiceImpl` — logica central de activos
- `AssetDeliveryService` — entrega de servicios
- `AssetPortInService` / `AssetPortinDelivery` — portabilidad numerica entrante
- `AssetDesconexionDelivery` — proceso de desconexion
- `AssetOwnershipService` — cambio de titularidad
- `AssetColivingService` — convivencia de estados (ej: migraciones)
- `AssetLeasingService` — servicios en modalidad leasing
- `AssetGeneralDelivery` — entrega generica
- `AssetNominateWorkaround` — workaround de nominacion
- `AssetDisconnectDatetimePassed` — control de fechas de desconexion
- `AssetPurchaseDateService` — fecha de compra/alta

Custom Settings relacionados:
- `AssetsMinimalDateFilter__c`
- `AvoidTriggerMasterAsset__c`

### 5.2 Ordenes y Cancelaciones
Gestion del ciclo de vida de ordenes de servicio.

Clases clave:
- `CancelAbandonedOrders*` (Batch, OTT, TrackingStatus, etc.) — cancelacion de ordenes abandonadas
- `CancellationProcess*` (Batch, Gestion, Subgestion) — proceso de baja
- `AnnulmentProcess` / `AnnulmentProcessManager` / `AnnulmentProcessQueueable` — anulacion de ordenes
- `AnnulmentProcessTriggerHandler` — trigger handler de anulaciones
- `AsyncProcessManager` / `AsyncExecuteJob` — procesamiento asincrono de ordenes

Custom Settings:
- `CancelAbandonedOrdersBatchGestion__c`
- `CancelAbandonedOrdersBatchOTT__c`
- `AnnulmentAvailableChannels__c`
- `AnnulmentChannelConfiguration__c`
- `AnnulmentTimeLimit__c`
- `CancelStandByCalloutOrders__c`
- `CancellationReasons__c`

### 5.3 Facturacion y Pagos
- `anularPagoButtonController` — anulacion de pagos desde UI
- `Bines__c` — tabla de BINs de tarjetas para validaciones
- `CardType__c` — tipos de tarjeta
- `Available_Credit__c` — credito disponible
- `BancoDomicilioFlag__c` / `BancoFlag__c` — flags de domiciliacion bancaria
- `codigosMotivoAjuste__c` — codigos de motivo de ajuste en facturacion

### 5.4 Cuentas y Contactos
- `AccountTriggers` / `AccountNotificationEventHelper` — trigger y notificaciones de cuenta
- `AccountUtils` / `AccountsSelector` — utilidades y selector pattern
- `AutorizadoCuenta__c` / `AutorizadoCuentaHistorico__c` — personas autorizadas para operar la cuenta
- `ContactoAutorizado__c` — contactos autorizados
- `AttributesByProfile__c` — atributos por perfil de cliente
- `AttributesRules__c` / `AttributesWeighing__c` — reglas y ponderacion de atributos

### 5.5 Domicilios y Cobertura
- `Address2__c` — objeto custom de domicilios (paralelo al Address estandar)
- `Account_x_Address2__c` — relacion cuenta-domicilio
- `AddressController` — controlador Apex para domicilios
- `CallejeroStagingObject__c` — callejero (staging para importacion)
- `AgrupadorLocalidades__c` — agrupacion de localidades para cobertura
- `AddressInputFields__c` — configuracion de campos de entrada de domicilio

### 5.6 Portabilidad Numerica
- `ConfiguracionPortout__c` — configuracion de portabilidad saliente
- `Actualiza_MSISDN_Setting__c` — actualizacion de MSISDN
- `AssetPortInService` / `AssetPortinDelivery` — alta por portabilidad entrante

### 5.7 Field Service / Visitas Tecnicas
- Paquete **AMCV2** para scheduling
- `AbsenceCalculateTravelTime` — trigger para calcular tiempos de viaje
- `CalculateTravelTimeOnServiceChange` — recalculo ante cambios de servicio
- Objetos: `AMC_Job__c`, `AMC_Job_Territory__c`, prioridades de agendamiento

### 5.8 Reintentos Automaticos
- `Automatic_Retry_Handler__c` / `AutomaticRetryHandlerBatch__c` / `AutomaticRetryService__c`
- `AutoRemoveBlacklistDays__c`
- Sugiere un mecanismo robusto de retry para callouts o procesos que pueden fallar

### 5.9 Configuracion y Settings
Gran cantidad de Custom Settings (`__c` de tipo jerarquico o de lista) usados como parametros de configuracion del sistema, evitando hardcodeo:
- `ConfParams__c` (ConfigurationParameters) — parametros generales
- `ConcurrentSessionsManagement__c` — sesiones concurrentes
- `CommunityProfileNames__c` — nombres de perfiles de comunidad
- `Case_Channel_Configuration__c` — configuracion de canales de casos
- `Contact_Motive__c` — motivos de contacto

---

## 6. Arquitectura de Codigo (Patrones)

La org sigue una arquitectura **enterprise Apex**, probablemente basada en **FFLIB (Apex Enterprise Patterns)**:

### 6.1 Selector Pattern
Clases que encapsulan consultas SOQL:
- `AccountsSelector`
- `ApplicationSelector`
- `Assets` (probablemente selector)

### 6.2 Service Layer
Logica de negocio desacoplada de triggers y controladores:
- `AssetService` / `AssetServiceImpl`
- `AssetDeliveryService`
- `AssetPortInService`
- `AssetOwnershipService`
- `AddressController` (posiblemente service tambien)

### 6.3 Trigger Handlers
Triggers que delegan logica a una clase handler:
- `AccountTriggers` → delega a handlers
- `AssetOrderTriggerHandler`
- `AnnulmentProcessTriggerHandler`
- `BusinessProcessTrigger`

### 6.4 Batch Jobs
Procesamiento masivo en background:
- `AbortOldAsyncJobsBatch`
- `AltaFlowAppBatch`
- `AddFlowMensualBatch1stStep` / `2ndStep`
- `CancelAbandonedOrders*Batch`
- `CancellationProcess*Batch`

### 6.5 Queueables
Procesamiento asincrono de menor escala:
- `AnnulmentAdjustmentProcessQueueable`
- `AnnulmentProcessQueueable`

### 6.6 Event-Driven
- `AccountNotificationEventHelper` — plataform events
- `AsyncExecuteJob` / `AsyncExecuteJobUpdate` — ejecucion asincrona basada en eventos
- `BatchSuborderEventTrigger` — trigger sobre eventos de subordenes

---

## 7. Triggers por Objeto (muestra)

| Trigger | Objeto inferido |
|---|---|
| `Account` | Account |
| `Application` | Application__c |
| `Attachment` / `AttachmentTrigger` | Attachment |
| `AssessmentAnswerTrigger` | AssessmentAnswer |
| `AssessmentQuestionTrigger` | AssessmentQuestion |
| `ArtifactVersionTrigger` | copado__Artifact_Version__c |
| `AsyncExecuteJob` / `AsyncExecuteJobUpdate` | Job asincrono custom |
| `AutomationRules` | copado__Automation_Rule__c |
| `BatchSuborderEventTrigger` | Evento de suborden |
| `BuildTaskTrigger` | copado__Build_Task__c |
| `BusinessProcessTrigger` | Proceso de negocio |
| `CalcMatrixRowConvergentDiscountTrigger` | Descuentos convergentes |
| `AbsenceCalculateTravelTime` | Ausencia (Field Service) |

Total: **507 triggers** en la org.

---

## 8. DevOps: Copado

El equipo usa **Copado** como plataforma de CI/CD. Esto implica:

- Los deployments entre ambientes pasan por pipelines de Copado
- Hay control de user stories vinculadas a cambios de metadata
- Se manejan branches de git por cada historia de usuario
- Hay quality gates (tests automaticos) antes de promover a produccion
- Los ambientes (sandbox, UAT, produccion) estan mapeados en `copado__Environment__c`

---

## 9. Resumen Ejecutivo

La org **tecostat** es el sandbox principal de una **gran telco argentina** que usa Salesforce como plataforma central para:

1. **Atencion al cliente** (Cases, Cuentas, Contactos autorizados)
2. **Gestion de servicios contratados** (Assets: fibra, movil, TV, internet)
3. **Ordenes de alta, baja y modificacion** de productos telecom
4. **Portabilidad numerica** entrante y saliente
5. **Visitas tecnicas** y field service (AMCV2)
6. **Facturacion y pagos** (domiciliacion bancaria, anulacion de pagos)
7. **DevOps** con Copado para controlar el ciclo de vida del desarrollo

La arquitectura sigue patrones enterprise maduros (Selectors, Services, Trigger Handlers, Batch, Queueable) con una gran cantidad de Custom Settings para parametrizacion del sistema sin necesidad de deployments.
