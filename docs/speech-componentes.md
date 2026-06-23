# Speech — Componentes desarrollados (1.5 min)

---

## WeatherController (Apex)

Clase server-side que consulta el clima en tiempo real.

- Recibe un `contactId`, lee la ciudad del contacto via SOQL
- Llama a la API de OpenWeatherMap con la ciudad
- La API Key y URL están en Custom Metadata (`Weather_Config__mdt`), no hardcodeadas
- Devuelve: temperatura, sensación térmica, humedad, viento, descripción e ícono
- Usa `cacheable=true` para mejorar performance en LWC

---

## PaymentScreen (LWC + OmniScript)

Pantalla de pago integrada con OmniScript via `OmniscriptBaseMixin` de Vlocity.

- El usuario selecciona **Crédito o Débito** y completa número de tarjeta, vencimiento y CVV
- Validaciones en tiempo real: formato de tarjeta (13-16 dígitos), vencimiento no expirado, CVV válido
- Al confirmar, procesa el pago en **modo mock** (simulación) con errores realistas de POS (timeout, comunicación, rechazo del emisor)
- Escribe los datos al JSON de OmniScript con `omniApplyCallResp` para que los pasos siguientes los usen
- Después del pago exitoso, avanza automáticamente al siguiente step con `omniNextStep()`
- Preparado para integración real con componente nativo del Squad Móvil (solo cambiar `MODO_MOCK_ACTIVO` a `false`)

---

## PaymentReceipt (LWC + OmniScript)

Comprobante de pago descargable.

- Lee los datos del pago desde `omniJsonData` (método, tarjeta enmascarada, token, vencimiento)
- Genera un número de comprobante único
- Muestra el resumen en pantalla
- Permite descargar el comprobante como archivo HTML (compatible con Locker Service de Salesforce)

---

## Flujo completo

```
OmniScript → PaymentScreen (pago) → PaymentReceipt (comprobante)
                  ↓                          ↓
         omniApplyCallResp()          omniJsonData (lectura)
```
