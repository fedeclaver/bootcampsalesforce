import { LightningElement, api, track, wire } from 'lwc';
import { getRecord, getFieldValue } from 'lightning/uiRecordApi';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getWeatherByAccountId from '@salesforce/apex/AccountWeatherController.getWeatherByAccountId';

import BILLING_LATITUDE  from '@salesforce/schema/Account.BillingLatitude';
import BILLING_LONGITUDE from '@salesforce/schema/Account.BillingLongitude';

// Si la org usa campos custom, reemplazá las dos líneas de arriba por:
// import BILLING_LATITUDE  from '@salesforce/schema/Account.Latitude__c';
// import BILLING_LONGITUDE from '@salesforce/schema/Account.Longitude__c';

const FIELDS = [BILLING_LATITUDE, BILLING_LONGITUDE];

export default class AccountWeather extends LightningElement {

    @api recordId;

    @track weatherData       = null;
    @track isLoading         = false;
    @track hasError          = false;
    @track errorMessage      = '';
    @track sinCoordenadas    = false;
    @track fechaSeleccionada = '';

    // Carga los campos de coordenadas para validar que existen antes de consultar
    @wire(getRecord, { recordId: '$recordId', fields: FIELDS })
    wiredAccount({ error, data }) {
        if (data) {
            const lat = getFieldValue(data, BILLING_LATITUDE);
            const lng = getFieldValue(data, BILLING_LONGITUDE);
            // Si la cuenta no tiene coordenadas, se muestra aviso en lugar del widget
            this.sinCoordenadas = (!lat || !lng);
        } else if (error) {
            this.showError('No se pudo cargar la información de la cuenta.');
        }
    }

    connectedCallback() {
        // Fecha por defecto: hoy
        this.fechaSeleccionada = this.hoy;
    }

    // Devuelve la fecha de hoy en formato YYYY-MM-DD (requerido por lightning-input type=date)
    get hoy() {
        return new Date().toISOString().split('T')[0];
    }

    handleFechaChange(event) {
        this.fechaSeleccionada = event.detail.value;
        // Limpiar resultado anterior al cambiar la fecha
        this.weatherData = null;
        this.hasError    = false;
    }

    handleConsultar() {
        if (!this.fechaSeleccionada) {
            this.dispatchEvent(new ShowToastEvent({
                title: 'Fecha requerida',
                message: 'Seleccioná una fecha antes de consultar el pronóstico.',
                variant: 'warning'
            }));
            return;
        }

        this.isLoading   = true;
        this.hasError    = false;
        this.weatherData = null;

        getWeatherByAccountId({
            accountId: this.recordId,
            fecha:     this.fechaSeleccionada
        })
            .then(result => {
                this.weatherData = result;
                this.isLoading   = false;
            })
            .catch(error => {
                this.showError(error.body?.message || 'Error al consultar el pronóstico del tiempo.');
            });
    }

    // Getters de estado para controlar qué sección del template se muestra
    get hasData() {
        return this.weatherData !== null && !this.isLoading && !this.hasError;
    }

    // Muestra la invitación inicial (antes de hacer cualquier consulta)
    get showInvitacion() {
        return !this.isLoading && !this.hasError && !this.hasData && !this.sinCoordenadas;
    }

    // Getters de presentación de datos climáticos
    get displayTemperatura() {
        return Math.round(this.weatherData?.temperatura) + ' °C';
    }

    get displayViento() {
        return this.weatherData?.velocidadViento + ' km/h';
    }

    get displayPrecipitacion() {
        return this.weatherData?.precipitacion + '%';
    }

    showError(message) {
        this.isLoading    = false;
        this.hasError     = true;
        this.errorMessage = message;
        this.weatherData  = null;
    }
}
