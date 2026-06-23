# Documentacion - Componente de Clima en Contactos

## Descripcion

El proyecto consiste en mostrar el clima actual dentro del layout de un Contacto en Salesforce. Para esto se uso la API de OpenWeatherMap que es gratuita y se integro mediante una clase Apex que hace el callout y devuelve los datos al LWC.

---

## Como funciona

Cuando abris un registro de Contacto, el componente toma la direccion del contacto (ciudad o codigo postal) y hace una llamada a la API de OpenWeatherMap para traer el clima de esa ubicacion. Todo esto pasa por una clase Apex que es la que se comunica con la API externa.

El flujo es basicamente:

- El LWC carga en el layout y recibe el id del contacto
- Llama al metodo de Apex con ese id
- El Apex busca la direccion del contacto y arma la URL para llamar a la API
- La API devuelve los datos del clima
- El LWC los muestra

---

## Componentes creados

### Custom Metadata - Weather_Config__mdt

Se creo un Custom Metadata Type para guardar la API Key y la URL base de OpenWeatherMap. Esto es para no poner la clave directamente en el codigo.

Tiene dos campos:
- API_Key__c: la clave de la API
- Base_URL__c: la url del endpoint

### Remote Site Setting

Se configuro el Remote Site Setting para permitir que Apex pueda hacer callouts a openweathermap.org. Sin esto Salesforce bloquea las llamadas externas.

### Clase Apex - WeatherController.cls

Esta clase es la que hace todo el trabajo del lado del servidor. Tiene un metodo principal `getWeatherByContactId` que recibe el id del contacto, busca su direccion y llama a la API.

Para armar la busqueda usa dos estrategias:
1. Si el contacto tiene ciudad usa q=ciudad,pais
2. Si solo tiene codigo postal usa zip=codigo,pais

Despues parsea la respuesta de la API y devuelve los datos al LWC.

### LWC - contactWeather

El componente visual que se pone en el layout. Muestra:
- La temperatura actual con un boton para cambiar entre Celsius y Fahrenheit
- El icono del clima
- Descripcion del clima
- Humedad, viento, temperatura maxima y minima, sensacion termica

Tambien maneja los estados de carga y error para que no quede la pantalla en blanco si algo falla.

---

## Configuracion necesaria para que funcione

### 1. Registrarse en OpenWeatherMap

Hay que crear una cuenta en https://openweathermap.org, ir a la seccion de API keys y copiar la clave que te generan. Puede tardar un rato en activarse.

### 2. Cargar la API Key en el Custom Metadata

Ir a Setup → Custom Metadata Types → Weather Config → Manage Records → Default y poner la API Key y la URL base ahi.

### 3. Verificar el Remote Site Setting

En Setup → Remote Site Settings tiene que estar activo el de OpenWeatherMap apuntando a https://api.openweathermap.org

### 4. Agregar el componente al layout de Contactos

Ir a Setup → Object Manager → Contact → Page Layouts, abrir el layout y desde la seccion Lightning Web Components arrastrar el componente contactWeather donde se quiera mostrar.

---

## Consideraciones

- El contacto tiene que tener al menos la ciudad o el codigo postal cargado en la direccion de correspondencia para que el componente pueda buscar el clima.
- Los codigos postales de Argentina no siempre funcionan bien con OpenWeatherMap, conviene usar la ciudad directamente.
- La API Key nunca esta escrita en el codigo, siempre se lee del Custom Metadata.

---

## Pruebas

Se implementaron pruebas unitarias en la clase WeatherController_Test.cls para cubrir los principales escenarios del Apex.
