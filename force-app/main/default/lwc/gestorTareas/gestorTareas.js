import { LightningElement, api, track } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import crearTarea from '@salesforce/apex/crearTareaController.crearTarea';
import obtenerTareas from '@salesforce/apex/crearTareaController.obtenerTareas';

export default class GestorTareas extends NavigationMixin(LightningElement) {
    @api recordId;

    @track tareasDataTable = [];
    @track tareaTemp = {
        nombre: '',
        fecha: '',
        estado: 'Not Started'
    };

    connectedCallback() {
        obtenerTareas({ accountId: this.recordId })
            .then((tareas) => {
                this.tareasDataTable = tareas;
            });
    }

    get estadoOptions() {
        return [
            { label: 'Not Started', value: 'Not Started' },
            { label: 'In Progress', value: 'In Progress' },
            { label: 'Completed', value: 'Completed' },
            { label: 'Waiting on someone else', value: 'Waiting on someone else' },
            { label: 'Deferred', value: 'Deferred' }
        ];
    }

    handleFormChange(event) {
        const campo = event.target.name;
        const valor = event.detail.value;
        this.tareaTemp = { ...this.tareaTemp, [campo]: valor };
    }

    agregarTarea() {
        if (this.tareaTemp.nombre.trim() !== '') {
            crearTarea({
                status: this.tareaTemp.estado,
                asunto: this.tareaTemp.nombre,
                recordId: this.recordId,
                fechaven: this.tareaTemp.fecha
            })
            .then(() => {
                return obtenerTareas({ accountId: this.recordId });
            })
            .then((tareas) => {
                this.tareasDataTable = tareas;
                this.tareaTemp = { nombre: '', fecha: '', estado: 'Not Started' };
                this.dispatchEvent(new ShowToastEvent({
                    title: 'Tarea creada',
                    message: 'La tarea fue creada correctamente.',
                    variant: 'success'
                }));
                this[NavigationMixin.Navigate]({
                    type: 'standard__objectPage',
                    attributes: {
                        objectApiName: 'Task',
                        actionName: 'list'
                    },
                    state: {
                        filterName: 'Recent'
                    }
                });
            })
            .catch((error) => {
                this.dispatchEvent(new ShowToastEvent({
                    title: 'Error al crear tarea',
                    message: error.body ? error.body.message : error.message,
                    variant: 'error'
                }));
            });
        }
    }
}
