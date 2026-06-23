# Reporte de Errores y Problemas: Org "tecostat"

---

## CRITICO — 1: 86% de las clases custom no compilan

| Dato | Valor |
|---|---|
| Clases custom totales | 3.564 |
| Clases custom con `IsValid = false` | **3.067 (86%)** |
| Clases de test invalidas | **1.657** |

La mayoria de las clases Apex custom de la org **no compilan**. Esto significa que:
- Esas clases no pueden ejecutarse en produccion
- Sus tests no pueden correr, lo que genera cobertura 0%
- Cualquier deployment que toque metadata relacionada fallara

**Causa probable:** el sandbox esta desincronizado de produccion. Faltan dependencias: objetos custom, campos, clases de paquetes o Custom Settings que existen en produccion pero no fueron incluidos en el sandbox refresh o en el deployment hacia este ambiente.

**Como verificar el error de una clase:**
```bash
sf data query --query "SELECT Name, Body FROM ApexClass WHERE Name = 'NombreClase'" --target-org tecostat --use-tooling-api
```

---

## CRITICO — 2: Cobertura de tests = 0% en clases de negocio criticas

Las clases mas importantes de la org tienen **cero lineas cubiertas** por tests. Esto es consecuencia directa del punto anterior (los tests no compilan), pero implica que si se intenta deployar a produccion, fallara el chequeo de cobertura minima (75%).

Las clases con mayor exposicion (0% cobertura, mas lineas sin cubrir):

| Clase | Lineas sin cobertura | Dominio |
|---|---|---|
| `taOrderController` | 2.108 | Ordenes |
| `taSalesSimulationInvoiceHandler` | 1.736 | Facturacion/Ventas |
| `GDC_ProductSpecApi` | 1.631 | Productos |
| `ta_UnifiedSalesProcess` | 1.602 | Proceso de ventas |
| `ta_care_SuspensionReconnectionHelper` | 1.542 | Suspension/Reconexion |
| `AnnulmentProcessManager` | 1.450 | Anulaciones |
| `taSalesAnnulmentHandler` | 1.406 | Anulaciones/Ventas |
| `UtilitiesAppointment` | 1.352 | Field Service |
| `TA360ViewController` | 1.285 | Vista 360 cliente |
| `GDC_RequirementController` | 1.129 | Requisitos |
| `IncidentController` | 1.113 | Incidentes |
| `TaTechCareTechnicalService` | 1.099 | Cuidado tecnico |
| `OrderTriggerHandler` | 1.011 (con solo 178 cubiertas) | Trigger de ordenes |
| `AddressController` | 864 | Domicilios |
| `AccountTriggers` | 171 | Trigger de cuentas |

---

## ALTO — 3: Triggers inactivos (codigo muerto en produccion)

Hay **7 triggers desactivados** que siguen existiendo en la org:

| Trigger | Objeto inferido |
|---|---|
| `normalizarCuit` | CUIT (documento fiscal argentino) |
| `SCPAccountRecordTypeMod` | Account |
| `ta_masiveIncident_closing` | Cierre masivo de incidentes |
| `ta_techCare_Delay_Notification_Trigger` | Notificaciones de demora |
| `trigMasterAccount` | Account |
| `trigMasterCase` | Case |
| `trigMasterOrder` | Order |

Triggers como `trigMasterAccount`, `trigMasterCase` y `trigMasterOrder` tienen nombre de "trigger maestro" (patron donde un solo trigger por objeto delega a handlers). Si estan inactivos y existen otros triggers activos sobre los mismos objetos, **la logica del trigger maestro no se ejecuta**, lo que puede causar comportamiento inconsistente.

---

## ALTO — 4: Multiples triggers sobre el mismo objeto

Salesforce no garantiza orden de ejecucion entre multiples triggers sobre el mismo objeto. Esto es un riesgo de comportamiento impredecible:

| Objeto | Triggers activos |
|---|---|
| `ServiceAppointment` | **7** |
| `ResourceAbsence` | **7** |
| `User` | **6** |
| `ServiceTerritoryMember` | **6** |
| `AssignedResource` | **6** |
| `ServiceTerritory` | **5** |
| `FSL__User_Territory__c` | **5** |
| `WorkOrderLineItem` | **4** |
| `Product2` | **4** |
| `ServiceResource` | **4** |
| `Account` | **4** |
| `WorkOrder` | **4** |
| `Attachment` | **4** |

La best practice de Salesforce es **un trigger por objeto** que delega a una clase handler. Tener 7 triggers sobre `ServiceAppointment` o `User` significa que no hay control sobre el orden en que se ejecutan, pudiendo generar conflictos, datos incorrectos o errores intermitentes dificiles de reproducir.

---

## MEDIO — 5: Paquetes no documentados previamente detectados

Al analizar los triggers se encontraron paquetes que no estaban en el inventario inicial:

| Namespace | Paquete | Uso detectado |
|---|---|---|
| `vlocity_cmt__` | **Vlocity / Salesforce Industries (OmniStudio)** | `CalculationMatrixRow__c`, `Promotion__c`, `OrchestrationEvent__e` — procesos de venta y catalogo de productos |
| `FSL__` | **Field Service Lightning (FSL)** | `Work_Rule__c`, `Scheduling_Policy__c`, `User_Territory__c` — scheduling avanzado |
| `et4ae5__` | **Marketing Cloud Connector (ExactTarget)** | `SendDefinition__c` — envio de comunicaciones |

**Vlocity/OmniStudio** es especialmente relevante: es la plataforma de catalogo de productos y procesos de venta que usan las telecoms. Su presencia explica objetos como `CalculationMatrix` y triggers sobre ellos. Cualquier customizacion que toque estos objetos debe hacerse con cuidado para no romper los procesos de Vlocity.

---

## MEDIO — 6: Clases con nombres de "workaround" o "fix" en produccion

Existen clases cuyo nombre revela que son soluciones temporales que quedaron permanentes:

- `AssetNominateWorkaround`
- `AttributeAssignmentFix`
- `AutomaticDebitSubsALTASFixBatch`
- `AutomaticDebitSubsBAJASFixBatch`
- `AutomaticDebitSubscriptionSalesFixBatch`
- `BatchRegulariceResourceIdFlow`
- `BatchRegulariceResourceIdFlowV2`

Esto es deuda tecnica consolidada. Son parches que resuelven problemas puntuales pero que nunca fueron refactorizados al codigo principal.

---

## MEDIO — 7: Clases de test duplicadas o inconsistentes

Se detectaron patrones como:
- `AttachmentTriggerHandler_Test` y `AttachmentTriggerHandlerTest` (dos clases de test para el mismo handler)
- `AccountsSelector_test` (con guion bajo) vs convencion general sin guion bajo

Esto sugiere falta de convencion de nombres uniforme y posibles tests redundantes o contradictorios.

---

## BAJO — 8: Scheduled Jobs sin errores activos (buena noticia parcial)

No se encontraron scheduled jobs (`CronTrigger`) en estado `ERROR` al momento de la consulta. Sin embargo, dado que el 86% de las clases no compila, los schedulables que referencian esas clases **fallarian en ejecucion** aunque el job este programado correctamente.

---

## Resumen de Prioridades

| # | Problema | Severidad | Impacto |
|---|---|---|---|
| 1 | 3.067 clases que no compilan | CRITICO | Funcionalidad rota, deployments bloqueados |
| 2 | 0% cobertura en clases criticas | CRITICO | No se puede deployar a produccion |
| 3 | Triggers inactivos con logica importante | ALTO | Comportamiento inconsistente |
| 4 | Multiples triggers por objeto | ALTO | Orden de ejecucion impredecible |
| 5 | Paquetes Vlocity/FSL/MC sin documentar | MEDIO | Riesgo de romper procesos al customizar |
| 6 | Clases "workaround" y "fix" permanentes | MEDIO | Deuda tecnica acumulada |
| 7 | Inconsistencia en nombres de test | BAJO | Mantenibilidad |

---

## Accion Inmediata Recomendada

El problema raiz es el **punto 1**. Antes de cualquier otra cosa, hay que identificar por que 3.067 clases no compilan. Lo mas probable es que el sandbox le falte metadata que si esta en produccion. El paso inicial seria:

```bash
# Ver los errores de compilacion de una clase especifica
sf data query \
  --query "SELECT Name, SymbolTable FROM ApexClass WHERE Name = 'taOrderController'" \
  --target-org tecostat \
  --use-tooling-api
```

O bien hacer un retrieve completo de produccion hacia el sandbox para sincronizar la metadata faltante.
