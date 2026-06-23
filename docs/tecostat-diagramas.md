# Diagramas: Org Salesforce "tecostat"

---

## Diagrama 1 — Arquitectura General (Capas)

```mermaid
graph TD
    subgraph UI["Capa de Presentacion"]
        LWC["Lightning Web Components"]
        VF["Visualforce Pages"]
        FLOW["Flows / Screen Flows"]
    end

    subgraph APEX["Capa Apex"]
        CTRL["Controllers\n(AddressController, ApproveCaseController,\nanularPagoButtonController...)"]
        SVC["Services\n(AssetService, AssetDeliveryService,\nAssetPortInService, AssetOwnershipService...)"]
        SEL["Selectors\n(AccountsSelector, ApplicationSelector,\nAssetsSelector...)"]
        TH["Trigger Handlers\n(AssetOrderTriggerHandler,\nAnnulmentProcessTriggerHandler...)"]
        BATCH["Batch Jobs\n(CancelAbandonedOrdersBatch,\nCancellationProcessBatch,\nAltaFlowAppBatch...)"]
        QUEUE["Queueables\n(AnnulmentProcessQueueable,\nAnnulmentAdjustmentProcessQueueable...)"]
        UTIL["Utils / Helpers\n(AccountUtils, AssetJSONReduction,\nAssetAttributesUtils...)"]
    end

    subgraph TRIGGERS["Triggers (507)"]
        TRG["Account, Application, Asset,\nBusinessProcess, Order,\nCalcMatrixRow, Attachment..."]
    end

    subgraph DATA["Capa de Datos"]
        STD["Objetos Estandar\n(Account, Contact, Case,\nOrder, Asset, ServiceAppointment...)"]
        CUST["Objetos Custom\n(Address2__c, AutorizadoCuenta__c,\nCancellationReasons__c, Bines__c...)"]
        CS["Custom Settings\n(ConfParams__c, AnnulmentTimeLimit__c,\nCancelAbandonedOrdersBatch*...)"]
        CMD["Custom Metadata\n(Weather_Config__mdt y otros)"]
    end

    subgraph PKGS["Paquetes Instalados"]
        COPADO["Copado\n(CI/CD, Pipelines, User Stories,\nDeployments, Quality Gates)"]
        AMCV2["AMCV2\n(Field Service Scheduling,\nJob Territories, Optimization)"]
        CB["Code Builder\n(IDE Web)"]
    end

    subgraph ASYNC["Procesamiento Asincrono"]
        PE["Platform Events\n(AccountNotificationEvent,\nBatchSuborderEvent...)"]
        AJ["Async Jobs\n(AsyncExecuteJob,\nAsyncProcessManager...)"]
    end

    UI --> APEX
    TRIGGERS --> TH
    TH --> SVC
    CTRL --> SVC
    SVC --> SEL
    SEL --> DATA
    SVC --> DATA
    BATCH --> SEL
    BATCH --> SVC
    QUEUE --> SVC
    UTIL --> SVC
    PE --> ASYNC
    AJ --> ASYNC
    ASYNC --> SVC
    APEX --> DATA
    COPADO -.->|gestiona deployments| APEX
    AMCV2 -.->|scheduling| STD
```

---

## Diagrama 2 — Dominios Funcionales y sus Relaciones

```mermaid
graph LR
    subgraph CLIENTE["Cliente"]
        ACC["Account\n(cuenta)"]
        CON["Contact\n(contacto)"]
        AUT["AutorizadoCuenta__c\nContactoAutorizado__c"]
        ATR["Atributos por Perfil\nAttributesByProfile__c"]
    end

    subgraph DOMICILIOS["Domicilios y Cobertura"]
        ADDR["Address2__c"]
        CALLE["CallejeroStagingObject__c"]
        AGRUP["AgrupadorLocalidades__c"]
        AXADDR["Account x Address2__c"]
    end

    subgraph SERVICIOS["Servicios Contratados (Assets)"]
        ASSET["Asset\n(servicio contratado)"]
        DELIVERY["Delivery Services\n(entrega, portin,\ndesconexion, leasing)"]
        COLIV["ColivingService\n(convivencia de estados)"]
        MSISDN["MSISDN\n(linea movil)"]
    end

    subgraph ORDENES["Ordenes"]
        ORD["Order"]
        ALTA["Alta / PortIn"]
        BAJA["Baja / Anulacion\nCancellationProcess\nAnnulmentProcess"]
        ABANDON["Cancel Abandoned\nOrders Batch"]
    end

    subgraph FACTURACION["Facturacion y Pagos"]
        PAGO["Pago / Anulacion Pago"]
        BANCO["BancoDomicilio\n(domiciliacion bancaria)"]
        BINES["Bines__c\n(validacion tarjetas)"]
        CRED["Available_Credit__c"]
    end

    subgraph FIELDSERVICE["Field Service (Visitas)"]
        SA["ServiceAppointment"]
        AMCJOB["AMC_Job__c"]
        TERRIT["AMC_Job_Territory__c"]
        TRAVEL["CalculateTravelTime"]
    end

    subgraph CASOS["Atencion al Cliente"]
        CASE["Case"]
        MOTIVE["Contact_Motive__c\n(motivo de contacto)"]
        CHANNEL["CaseChannelConf__c"]
    end

    subgraph DEVOPS["DevOps (Copado)"]
        PIPE["Pipeline"]
        US["User Story"]
        DEPLOY["Deployment"]
        ENV["Environments\n(sandbox/UAT/prod)"]
    end

    ACC --> CON
    ACC --> AUT
    ACC --> ATR
    ACC --> AXADDR
    AXADDR --> ADDR
    ADDR --> CALLE
    ADDR --> AGRUP

    ACC --> ASSET
    ASSET --> DELIVERY
    ASSET --> COLIV
    ASSET --> MSISDN

    ACC --> ORD
    ORD --> ALTA
    ORD --> BAJA
    ORD --> ABANDON
    ALTA --> ASSET
    BAJA --> ASSET

    ACC --> PAGO
    PAGO --> BANCO
    PAGO --> BINES
    ACC --> CRED

    ORD --> SA
    SA --> AMCJOB
    AMCJOB --> TERRIT
    SA --> TRAVEL

    ACC --> CASE
    CASE --> MOTIVE
    CASE --> CHANNEL

    PIPE --> US
    US --> DEPLOY
    DEPLOY --> ENV
```

---

## Diagrama 3 — Ciclo de Vida de un Servicio (Asset)

```mermaid
stateDiagram-v2
    [*] --> OrdenAlta : Cliente solicita servicio

    OrdenAlta --> PortIn : Es portabilidad entrante
    OrdenAlta --> AltaNueva : Es alta nueva

    PortIn --> AssetActivo : AssetPortInService\nAssetPortinDelivery
    AltaNueva --> AssetActivo : AssetDeliveryService\nAssetGeneralDelivery

    AssetActivo --> VisitaTecnica : Requiere instalacion\n(ServiceAppointment / AMCV2)
    VisitaTecnica --> AssetActivo : Instalacion exitosa

    AssetActivo --> CambioTitularidad : AssetOwnershipService
    CambioTitularidad --> AssetActivo

    AssetActivo --> Coliving : Migracion de plan\nAssetColivingService
    Coliving --> AssetActivo

    AssetActivo --> OrdenBaja : Cliente solicita baja

    OrdenBaja --> CancellationProcess : Baja normal
    OrdenBaja --> AnnulmentProcess : Anulacion

    CancellationProcess --> AssetInactivo
    AnnulmentProcess --> AssetInactivo

    AssetInactivo --> [*]

    OrdenAlta --> Abandonada : Sin actividad
    Abandonada --> Cancelada : CancelAbandonedOrdersBatch
    Cancelada --> [*]
```
