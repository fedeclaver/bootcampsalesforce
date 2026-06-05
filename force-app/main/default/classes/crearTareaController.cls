public with sharing class crearTareaController {
    public crearTareaController() {
    }

    @AuraEnabled
    public static void crearTarea(String status, String asunto, String recordId, String fechaven){
        Contact con = [SELECT Id FROM Contact WHERE AccountId =: recordId LIMIT 1];
        Task tarea = new Task(
            WhatId = recordId,
            WhoId = con.Id,
            Status = status,
            Subject = asunto,
            ActivityDate = Date.valueOf(fechaven),
            OwnerId = UserInfo.getUserId()
        );
        insert tarea;
    }

    @AuraEnabled(cacheable=true)
    public static List<Task> obtenerTareas(String accountId){
        return [
            SELECT Id, Subject, Status, ActivityDate
            FROM Task
            WHERE WhatId =: accountId
            ORDER BY CreatedDate DESC
        ];
    }
}
