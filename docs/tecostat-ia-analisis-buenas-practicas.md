# Analisis de Buenas Practicas — IA en la Org tecostat

> Este documento sirve como contexto completo para continuar el analisis en la app de escritorio de Claude.
> Fecha: 2026-06-23
> Referencia: `docs/tecostat-ia-features.md` (inventario completo)

---

## Contexto

Org Salesforce de **Telecom Argentina** (telco). Sandbox `tecostat`. La org usa **Agentforce** (agentes de IA de Salesforce), **Bot Mi Personal** (bot conversacional propio) y **Yoizen** (bot externo). El codigo fue analizado via Tooling API.

---

## 1. Patrones Encontrados vs Buenas Practicas de Agentforce

### 1.1 Patron Dispatcher Unico (InvocableMethod)

**Lo que hacen:**
- `TecoAgentUnifiedInvoker`: un unico `@InvocableMethod` que rutea por `action` (string)
- `FAN_AgentforceCRM`: un unico `@InvocableMethod` que rutea por `target` + `action`

**Buena practica de Salesforce:** SI. Salesforce recomienda exponer un unico punto de entrada invocable por dominio, y rutear internamente. Esto evita proliferacion de acciones en el Agent Builder.

**Evaluacion:** CUMPLE. Ambas clases siguen el patron correctamente. `FAN_AgentforceCRM` es mas maduro con alias normalizados (`TARGET_ALIASES`).

---

### 1.2 Estructura de Input/Output

**TecoAgentUnifiedInvoker:**
```java
public class Request {
    @InvocableVariable public String action;
    @InvocableVariable public String payloadJson; // JSON genérico
}
// Retorna List<List<IncidenteWrapper>> con RichLink
```

**FAN_AgentforceCRM:**
```java
public class WrapperRequest {
    @InvocableVariable public String methodName;
    @InvocableVariable public String target;
    @InvocableVariable public String action;
    @InvocableVariable public Id serviceAccountId;
    @InvocableVariable public Id assetId;
    // ... campos tipados
}
public class WrapperResponse {
    @InvocableVariable public Boolean success;
    @InvocableVariable public String message;
    @InvocableVariable public String result; // JSON serializado
}
```

**Buena practica:** Las variables invocables deben tener `label` y `description` claros para que el LLM del agente entienda que pedir al usuario. Los campos deben ser tipados (no JSON crudo) cuando sea posible.

**Evaluacion:**

| Criterio | TecoAgentUnifiedInvoker | FAN_AgentforceCRM |
|---|---|---|
| Labels descriptivos | PARCIAL (tiene labels pero genericos) | SI (buenos labels y descriptions) |
| Campos tipados vs JSON crudo | NO CUMPLE (`payloadJson` es JSON crudo) | CUMPLE (campos tipados + action string) |
| Response estructurado | CUMPLE (RichLink con campos nombrados) | PARCIAL (result es JSON string serializado) |
| Descriptions para el LLM | PARCIAL | SI |

**Problema principal en `TecoAgentUnifiedInvoker`:** El payload es un JSON string generico. El LLM del agente no puede inferir la estructura necesaria para cada accion. Esto obliga a configurar instrucciones explicitas en el Topic/Action del Agent Builder. Es fragil.

**Problema en `FAN_AgentforceCRM`:** El `result` es un string JSON serializado que el agente tiene que parsear. Idealmente deberia ser una estructura tipada, pero dado que rutea a multiples servicios con outputs distintos, el JSON es un compromiso razonable.

---

### 1.3 Manejo de Errores

**TecoAgentUnifiedInvoker:**
```java
// Lanza excepciones directamente
throw new TecoAgentUnifiedInvokerException('action is required.');
throw new TecoAgentUnifiedInvokerException('Unsupported action: ' + req.action);
```

**FAN_AgentforceCRM:**
```java
// Captura excepciones y devuelve response estructurado
centralResp.success = false;
centralResp.message = 'Unexpected error: ' + e.getMessage();
centralResp.result = JSON.serialize(new Map<String,Object>{'exception' => e.getMessage()});
```

**Buena practica:** Los metodos invocables para Agentforce **nunca deben lanzar excepciones sin atrapar**. Una excepcion no manejada hace que el agente falle silenciosamente o muestre un error generico al usuario. Siempre retornar un response con `success = false` y un `message` claro.

**Evaluacion:**
- `TecoAgentUnifiedInvoker`: **NO CUMPLE** — Lanza excepciones no manejadas. Si el payload JSON esta malformado o falta una key, el agente se rompe.
- `FAN_AgentforceCRM`: **CUMPLE** — Toda excepcion se captura y se retorna como response controlado.

---

### 1.4 Bulkificacion

**TecoAgentUnifiedInvoker:**
```java
// Itera sobre requests, acumula resultados, mapea al final
for (Request req : requests) { ... }
for (Incidente__c currentIncident : extractedIncidentList) { ... }
```

**FAN_AgentforceCRM:**
```java
for (WrapperRequest w : requests) {
    FAN_AgentforceCRM_DTO.Response centralResp = routeRequestFromWrapper(w);
    out.add(fromCentral(centralResp));
}
```

**Buena practica:** Los `@InvocableMethod` deben manejar listas pero en Agentforce tipicamente se invoca con un solo elemento. Aun asi, no deben hacer SOQL/DML dentro del loop.

**Evaluacion:**
- `TecoAgentUnifiedInvoker`: **PARCIAL** — Acumula resultados pero delega a `IncidentController` que internamente hace SOQL. Si se pasan multiples requests, cada uno ejecuta SOQLs individuales.
- `FAN_AgentforceCRM`: **PARCIAL** — Cada request se procesa individualmente. `handleAsset` hace 1 SOQL por request para incidentes. `handleIFS_S218` hace 1 SOQL al Contact por request.

---

### 1.5 Seguridad (CRUD/FLS)

**TecoAgentUnifiedInvoker:**
```java
global class TecoAgentUnifiedInvoker { // SIN 'with sharing'
```

**FAN_AgentforceCRM:**
```java
public with sharing class FAN_AgentforceCRM { // CON 'with sharing'
```

**IncidentController (delegado):**
```java
global class IncidentController { // SIN 'with sharing'
// Ademas: @SuppressWarnings('PMD.ApexCRUDViolation')
```

**Buena practica:** Las clases invocables de Agentforce DEBEN usar `with sharing` para respetar permisos del usuario. Ademas, idealmente verificar CRUD/FLS antes de DML.

**Evaluacion:**
- `FAN_AgentforceCRM`: **CUMPLE** `with sharing`
- `TecoAgentUnifiedInvoker`: **NO CUMPLE** — Es `global` sin `with sharing`. Combinado con que `IncidentController` suprime PMD CRUD violations, un agente podria potencialmente leer/escribir datos sin restriccion de perfil.
- `IncidentController`: **NO CUMPLE** — Ni `with sharing` ni verificacion CRUD. Las queries son dinamicas (`Database.query(fullQuery)`) con campos concatenados, lo que es un riesgo potencial de SOQL injection (aunque se usa `String.escapeSingleQuotes`).

---

### 1.6 Separacion de Responsabilidades

**Buena practica:** El Invocable debe ser solo un "thin adapter" que mapea input/output. La logica de negocio va en Service classes separadas.

| Clase | Cumple |
|---|---|
| `TecoAgentUnifiedInvoker` | **SI** — Solo mapea y delega a `IncidentController` |
| `FAN_AgentforceCRM` | **PARCIAL** — El invoke() delega a handlers privados, pero `handleAsset` tiene logica de negocio inline (filtrado de incidentes por funcionalidad, sets de retentionValues hardcodeados). Deberia estar en un Service. |
| `FSLN_AgentforceBookingService` | **NO** — Toda la logica esta en la misma clase (queries a SA, OperatingHours, SchedulingPolicy, llamada a FSL API). Es un monolito. |
| `FSLN_DiagnosticoVecinosAgentforce` | **PARCIAL** — Mezcla armado de contexto, callouts HTTP y parseo de response en una sola clase, pero la complejidad del flujo lo justifica parcialmente. |

---

### 1.7 Descriptions para el LLM del Agente

**Buena practica:** Los labels y descriptions de `@InvocableMethod` y `@InvocableVariable` son lo que el LLM de Agentforce lee para decidir que accion ejecutar y que parametros pedir. Deben ser claros, en el idioma del agente, y describir el "cuando usar".

**Evaluacion:**

| Clase | Label | Description | Calidad |
|---|---|---|---|
| `TecoAgentUnifiedInvoker` | `FAN_Agentforce_IncidenteOperations` | "Single entry point for Agent Incident operations; routes by Action to underlying services" | BUENA — clara pero tecnica |
| `FAN_AgentforceCRM` | `FAN Asistente de Gestion` | "Unified entry point to call Account, Asset and Customer validations and IP services" | BUENA |
| `FSLN_AgentforceBookingService` | `Get Available Time Slots` | "Devuelve los time slots disponibles para una Service Appointment existente" | MUY BUENA — bilingue y clara |
| `FSLN_AgentforceDispatchService` | `Confirm SA & Dispatch` | (sin description) | REGULAR — falta description |
| `FSLN_DiagnosticoVecinosAgentforce` | (sin label ni description) | `@InvocableMethod()` vacio | **MALA** — el LLM no sabe cuando invocar esta accion |
| `CasuisticsHandlerBot` | `Casuistics Handler` | (sin description) | REGULAR |

---

## 2. Patrones del Bot Mi Personal

### 2.1 Arquitectura

```
Flow (Bot_Mi_Personal_Flow_Handler)
    ↓ @InvocableMethod
CasuisticsHandlerBot (controlador)
    ├── CasuisticsConnectionUtilBot (callouts a APIs: getPlanDetail, getBillings, getAccountStatus)
    ├── CasuisticsIndentifierUtilBot (identificacion de escenarios)
    ├── CheckBusinessHoursBot (horarios de atencion)
    └── ConstantsBot (constantes/enums)
```

**Buena practica:** Bots de Salesforce deben separar la logica del controlador de las conexiones y la identificacion de casuisticas.

**Evaluacion:** **CUMPLE** — Buena separacion en 5 clases con responsabilidades claras. El handler orquesta, el connection util hace callouts, el identifier determina escenarios, y las constantes estan centralizadas.

### 2.2 Metadata-Driven

Usa `Bot_CasuisticsMetadata__mdt` (Custom Metadata Type) para configurar las casuisticas sin necesidad de deployment.

**Evaluacion:** **CUMPLE** — Es la practica recomendada para configuracion de bots.

---

## 3. Resumen de Cumplimiento

| Practica | TecoAgentUnified | FAN_AgentforceCRM | FSLN_Booking | FSLN_Diagnostico | Bot Mi Personal |
|---|---|---|---|---|---|
| Dispatcher unico | SI | SI | N/A (accion directa) | N/A | SI (via Flow) |
| Input tipado | NO (JSON crudo) | SI | SI | SI | SI (via Flow) |
| Output estructurado | SI (RichLink) | PARCIAL (JSON string) | SI (SlotResult) | SI (ApiResult) | SI (via Flow vars) |
| Manejo de errores | NO (throws) | SI | SI (try/catch) | SI | SI |
| with sharing | NO | SI | SI | NO especificado | SI |
| Separacion de concerns | SI | PARCIAL | NO | PARCIAL | SI |
| Descriptions para LLM | BUENA | BUENA | MUY BUENA | MALA | REGULAR |
| Bulkificacion | PARCIAL | PARCIAL | N/A | N/A | N/A |
| Metadata-driven config | NO | NO (aliases hardcoded) | NO | SI (Named Cred + CMD) | SI (CMD) |

---

## 4. Problemas Criticos (ordenados por impacto)

### P1. `IncidentController` sin `with sharing` + SOQL dinamico
**Riesgo:** Alto. El controlador principal de incidentes que usan todos los agentes no tiene `with sharing` y construye queries SOQL dinamicas con campos concatenados. Si bien usa `escapeSingleQuotes`, la combinacion con `@SuppressWarnings('PMD.ApexCRUDViolation')` significa que no hay verificacion de permisos.
**Recomendacion:** Agregar `with sharing` a `IncidentController` o crear un wrapper con sharing para los metodos que usan los agentes.

### P2. `TecoAgentUnifiedInvoker` lanza excepciones sin atrapar
**Riesgo:** Medio-Alto. Si el JSON del payload esta malformado, el agente falla con error generico. El usuario no recibe un mensaje util.
**Recomendacion:** Envolver toda la logica del `for` en try/catch y retornar una lista vacia con un wrapper de error.

### P3. `FSLN_DiagnosticoVecinosAgentforce` sin labels ni descriptions
**Riesgo:** Medio. El LLM del agente no tiene informacion semantica para decidir cuando usar esta accion. Depende enteramente de la configuracion manual del Topic.
**Recomendacion:** Agregar label y description descriptivos al `@InvocableMethod`.

### P4. `TecoAgentUnifiedInvoker` usa JSON crudo como input
**Riesgo:** Medio. El agente no puede inferir la estructura del payload. Requiere instrucciones explicitas en el Agent Builder.
**Recomendacion:** Reemplazar `payloadJson` con campos tipados, o al menos documentar el schema esperado en la description.

### P5. Logica de negocio inline en `FAN_AgentforceCRM.handleAsset`
**Riesgo:** Bajo. Sets hardcodeados de funcionalidades de retencion. Si cambian los valores, hay que hacer deploy.
**Recomendacion:** Mover a Custom Metadata o Custom Setting.

---

## 5. Lo que esta bien hecho

1. **Patron dispatcher** bien implementado en ambas clases principales
2. **RichLink** en `TecoAgentUnifiedInvoker` para mostrar incidentes como links ricos en la UI del agente
3. **FAN_AgentforceCRM** con alias normalizados, DTO central, y manejo de errores consistente
4. **FSLN_AgentforceBookingService** con SlotResult tipado y buenas descriptions bilingues
5. **Bot Mi Personal** con arquitectura limpia de 5 clases y metadata-driven
6. **Flujo automatico Agentforce → iTracker** con CDC + @future para desacoplar callouts
7. **Named Credentials** en las clases FSLN para credenciales seguras

---

## Prompt para continuar en la app de Claude

Si queres seguir explorando este analisis en la app de escritorio de Claude, podes copiar lo siguiente:

---

### PROMPT

```
Soy desarrollador Salesforce en Telecom Argentina. Nuestra org tiene implementaciones
de Agentforce (agentes de IA) y bots conversacionales. Acabo de hacer un analisis de
buenas practicas del codigo. Te voy a pegar el documento completo para que:

1. Me expliques cada hallazgo en detalle, como si fuera una clase/tutoria
2. Me des ejemplos de como deberia verse el codigo corregido
3. Me priorices que cambios hacer primero
4. Me expliques los conceptos de Agentforce que no conozca

Mi nivel: conozco Apex y LWC, pero estoy aprendiendo Agentforce.
El documento es el siguiente:

[PEGAR ESTE DOCUMENTO COMPLETO AQUI]
```

---
