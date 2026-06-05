import { LightningElement, api } from 'lwc';

export default class DataTableTareas extends LightningElement {
    columnas = [
        { label: 'Asunto', fieldName: 'Subject', type: 'text' },
        { label: 'Oportunidad', fieldName: 'website', type: 'url' },
        { label: 'Cuenta', fieldName: 'AccountId', type: 'text' },
        { label: 'Estado', fieldName: 'Status', type: 'text' },
        { label: 'Fecha vencimiento', fieldName: 'closeAt', type: 'date'  }
    ];

    @api tareasDataTable = [];
}