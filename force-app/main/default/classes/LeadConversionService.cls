/**
 * Lead Conversion Service
 * Provides both REST API endpoint and Flow-invocable method for lead conversion
 * Can be called from:
 * 1. REST API: POST /services/apexrest/Lead/{leadId}/convert
 * 2. Salesforce Flow: Use the "Convert Lead" apex action
 */
@RestResource(urlMapping='/Lead/*/convert')
global with sharing class LeadConversionService {

    /**
     * REST API endpoint for lead conversion
     * Usage: POST /services/apexrest/Lead/{leadId}/convert
     */
    @HttpPost
    global static void convertLeadREST() {
        RestRequest req = RestContext.request;
        RestResponse res = RestContext.response;
        res.addHeader('Content-Type', 'application/json');

        String leadId = req.requestURI.substring(req.requestURI.lastIndexOf('/convert')-18, req.requestURI.lastIndexOf('/convert'));

        try {
            LeadConversionResult result = performLeadConversion(leadId, null, null, true);

            Map<String, Object> responseBody = new Map<String, Object>{
                'success' => true,
                'accountId' => result.accountId,
                'contactId' => result.contactId,
                'opportunityId' => result.opportunityId
            };

            res.responseBody = Blob.valueOf(JSON.serialize(responseBody));
            res.statusCode = 200;

        } catch(Exception ex) {
            handleRESTError(res, ex);
        }
    }

    /**
     * Invocable method for Salesforce Flow
     * Can be called from Flow Builder as an Apex Action
     */
    @InvocableMethod(label='Convert Lead' description='Converts a lead to Account, Contact, and optionally Opportunity')
    global static List<LeadConversionResult> convertLeadFlow(List<LeadConversionRequest> requests) {
        List<LeadConversionResult> results = new List<LeadConversionResult>();

        for(LeadConversionRequest request : requests) {
            try {
                LeadConversionResult result = performLeadConversion(
                    request.leadId,
                    request.accountId,
                    request.opportunityName,
                    request.createOpportunity
                );
                results.add(result);
            } catch(Exception ex) {
                LeadConversionResult errorResult = new LeadConversionResult();
                errorResult.success = false;
                errorResult.errorMessage = ex.getMessage();
                results.add(errorResult);
            }
        }

        return results;
    }

    /**
     * Core lead conversion logic used by both REST and Flow
     */
    private static LeadConversionResult performLeadConversion(String leadId, String existingAccountId, String opportunityName, Boolean createOpportunity) {
        // Validate lead exists and is not already converted
        Lead leadToConvert = [
            SELECT Id, Name, Company, IsConverted
            FROM Lead
            WHERE Id = :leadId
            LIMIT 1
        ];

        if(leadToConvert.IsConverted) {
            throw new LeadConversionException('Lead is already converted');
        }

        // Setup conversion
        Database.LeadConvert lc = new Database.LeadConvert();
        lc.setLeadId(leadId);

        // Set existing account if provided
        if(String.isNotBlank(existingAccountId)) {
            lc.setAccountId(existingAccountId);
        }

        // Set opportunity creation preference
        lc.setDoNotCreateOpportunity(!createOpportunity);
        if(createOpportunity && String.isNotBlank(opportunityName)) {
            lc.setOpportunityName(opportunityName);
        }

        // Get converted status
        LeadStatus convertStatus = [
            SELECT Id, MasterLabel
            FROM LeadStatus
            WHERE IsConverted = true
            LIMIT 1
        ];
        lc.setConvertedStatus(convertStatus.MasterLabel);

        // Perform conversion
        Database.LeadConvertResult lcr = Database.convertLead(lc);

        if(!lcr.isSuccess()) {
            String errorMessage = '';
            for(Database.Error error : lcr.getErrors()) {
                errorMessage += error.getMessage() + '; ';
            }
            throw new LeadConversionException('Lead conversion failed: ' + errorMessage);
        }

        // Build result
        LeadConversionResult result = new LeadConversionResult();
        result.success = true;
        result.leadId = leadId;
        result.accountId = lcr.getAccountId();
        result.contactId = lcr.getContactId();
        result.opportunityId = lcr.getOpportunityId();

        // Log success
        System.debug(LoggingLevel.INFO, 'Successfully converted Lead: ' + leadId);

        return result;
    }

    /**
     * Handle REST API errors
     */
    private static void handleRESTError(RestResponse res, Exception ex) {
        System.debug(LoggingLevel.ERROR, 'Lead conversion error: ' + ex.getMessage() + '\n' + ex.getStackTraceString());

        Integer statusCode = 500;
        String errorCode = 'INTERNAL_ERROR';

        if(ex instanceof LeadConversionException) {
            statusCode = 400;
            errorCode = 'CONVERSION_ERROR';
        } else if(ex.getMessage().contains('INVALID_ID')) {
            statusCode = 404;
            errorCode = 'NOT_FOUND';
        } else if(ex.getMessage().contains('INSUFFICIENT_ACCESS')) {
            statusCode = 403;
            errorCode = 'FORBIDDEN';
        }

        Map<String, Object> errorResponse = new Map<String, Object>{
            'success' => false,
            'errorCode' => errorCode,
            'message' => ex.getMessage()
        };

        res.responseBody = Blob.valueOf(JSON.serialize(errorResponse));
        res.statusCode = statusCode;
    }

    /**
     * Input wrapper class for Flow invocable method
     */
    global class LeadConversionRequest {
        @InvocableVariable(label='Lead ID' description='ID of the Lead to convert' required=true)
        global String leadId;

        @InvocableVariable(label='Account ID' description='Optional: Existing Account ID to attach the Contact to')
        global String accountId;

        @InvocableVariable(label='Create Opportunity' description='Whether to create an Opportunity (default: true)')
        global Boolean createOpportunity = true;

        @InvocableVariable(label='Opportunity Name' description='Optional: Custom name for the Opportunity')
        global String opportunityName;
    }

    /**
     * Output wrapper class for Flow invocable method
     */
    global class LeadConversionResult {
        @InvocableVariable(label='Success' description='Whether the conversion was successful')
        global Boolean success;

        @InvocableVariable(label='Lead ID' description='ID of the converted Lead')
        global String leadId;

        @InvocableVariable(label='Account ID' description='ID of the created/linked Account')
        global String accountId;

        @InvocableVariable(label='Contact ID' description='ID of the created Contact')
        global String contactId;

        @InvocableVariable(label='Opportunity ID' description='ID of the created Opportunity (if applicable)')
        global String opportunityId;

        @InvocableVariable(label='Error Message' description='Error message if conversion failed')
        global String errorMessage;
    }

    /**
     * Custom exception class for lead conversion errors
     */
    public class LeadConversionException extends Exception {}
}