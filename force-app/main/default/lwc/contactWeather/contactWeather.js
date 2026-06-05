import { LightningElement, api, track, wire } from 'lwc';
import { getRecord }                          from 'lightning/uiRecordApi';
import getWeatherByContactId                  from '@salesforce/apex/WeatherController.getWeatherByContactId';

// Campos del contacto que necesitamos observar
const FIELDS = [
    'Contact.MailingCity',
    'Contact.MailingCountry',
    'Contact.MailingState'
];

export default class ContactWeather extends LightningElement {

    // recordId lo inyecta Salesforce automáticamente cuando el LWC
    // está en un layout de registro (página de Contacto)
    @api recordId;

    // Variables de estado
    @track weatherData  = null;   // datos del clima parseados
    @track isLoading    = false;
    @track hasError     = false;
    @track errorMessage = '';
    @track useCelsius   = true;   // toggle de unidad

    // ─── Wire: observa el registro del contacto ───────────────────────────────
    // Cuando cambia la dirección del contacto, este wire se dispara automáticamente
    @wire(getRecord, { recordId: '$recordId', fields: FIELDS })
    wiredContact({ error, data }) {
        if (data) {
            // El contacto cargó → pedimos el clima
            this.loadWeather();
        } else if (error) {
            this.showError('No se pudo cargar el contacto.');
        }
    }

    // ─── Llama al Apex controller ─────────────────────────────────────────────
    loadWeather() {
        this.isLoading = true;
        this.hasError  = false;

        getWeatherByContactId({ contactId: this.recordId })
            .then(result => {
                this.weatherData = result;
                this.isLoading   = false;
            })
            .catch(error => {
                const msg = error.body?.message || 'Error desconocido';
                this.showError(msg);
            });
    }

    // ─── Getters computados ───────────────────────────────────────────────────

    get hasData() {
        return this.weatherData !== null && !this.isLoading && !this.hasError;
    }

    // Convierte °C → °F si el usuario eligió Fahrenheit
    get displayTemperature() {
        return this.formatTemp(this.weatherData?.temperature);
    }
    get displayFeelsLike() {
        return this.formatTemp(this.weatherData?.feelsLike);
    }
    get displayTempMax() {
        return this.formatTemp(this.weatherData?.tempMax);
    }
    get displayTempMin() {
        return this.formatTemp(this.weatherData?.tempMin);
    }

    // Etiqueta del botón de unidad
    get unitLabel() {
        return this.useCelsius ? 'Cambiar a °F' : 'Cambiar a °C';
    }

    // ─── Handlers ─────────────────────────────────────────────────────────────

    toggleUnit() {
        this.useCelsius = !this.useCelsius;
    }

    // ─── Helpers privados ─────────────────────────────────────────────────────

    formatTemp(celsius) {
        if (celsius == null) return '—';
        if (this.useCelsius) {
            return Math.round(celsius) + ' °C';
        }
        // Fórmula de conversión: (°C × 9/5) + 32
        return Math.round((celsius * 9) / 5 + 32) + ' °F';
    }

    showError(message) {
        this.isLoading    = false;
        this.hasError     = true;
        this.errorMessage = message;
        this.weatherData  = null;
    }
}
