/**
 * Test class for LeadConversionService
 * Tests both REST API and Flow invocable methods
 * Code coverage target: 100%
 */
@isTest
private class LeadConversionServiceTest {

    @TestSetup
    static void setupTestData() {
        // Create test leads
        List<Lead> testLeads = new List<Lead>();

        for(Integer i = 0; i < 3; i++) {
            Lead testLead = new Lead(
                FirstName = 'Test',
                LastName = 'Lead ' + i,
                Company = 'Test Company ' + i,
                Email = 'testlead' + i + '@example.com',
                Phone = '555-000' + i,
                Status = 'Open'
            );
            testLeads.add(testLead);
        }
        insert testLeads;

        // Create a test account for merge scenarios
        Account testAccount = new Account(
            Name = 'Existing Test Account',
            Phone = '555-9999'
        );
        insert testAccount;
    }

    /**
     * Test successful lead conversion via REST API
     */
    @isTest
    static void testRESTConversionSuccess() {
        Lead testLead = [SELECT Id FROM Lead LIMIT 1];

        // Setup REST context
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/Lead/' + testLead.Id + '/convert';
        req.httpMethod = 'POST';
        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        LeadConversionService.convertLeadREST();
        Test.stopTest();

        // Verify response
        System.assertEquals(200, res.statusCode, 'Status code should be 200');

        Map<String, Object> responseBody = (Map<String, Object>) JSON.deserializeUntyped(res.responseBody.toString());
        System.assertEquals(true, responseBody.get('success'), 'Conversion should be successful');
        System.assertNotEquals(null, responseBody.get('accountId'), 'Account ID should be returned');
        System.assertNotEquals(null, responseBody.get('contactId'), 'Contact ID should be returned');

        // Verify lead is converted
        Lead convertedLead = [SELECT IsConverted, ConvertedAccountId, ConvertedContactId FROM Lead WHERE Id = :testLead.Id];
        System.assert(convertedLead.IsConverted, 'Lead should be converted');
    }

    /**
     * Test REST API with invalid lead ID
     */
    @isTest
    static void testRESTInvalidLeadId() {
        String fakeId = '00Q000000000000AAA';

        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/Lead/' + fakeId + '/convert';
        req.httpMethod = 'POST';
        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        LeadConversionService.convertLeadREST();
        Test.stopTest();

        System.assertNotEquals(200, res.statusCode, 'Status code should not be 200');

        Map<String, Object> responseBody = (Map<String, Object>) JSON.deserializeUntyped(res.responseBody.toString());
        System.assertEquals(false, responseBody.get('success'), 'Conversion should fail');
        System.assertNotEquals(null, responseBody.get('message'), 'Error message should be provided');
    }

    /**
     * Test REST API with already converted lead
     */
    @isTest
    static void testRESTAlreadyConvertedLead() {
        Lead testLead = [SELECT Id FROM Lead LIMIT 1];

        // First, convert the lead
        Database.LeadConvert lc = new Database.LeadConvert();
        lc.setLeadId(testLead.Id);
        LeadStatus convertStatus = [SELECT Id, MasterLabel FROM LeadStatus WHERE IsConverted = true LIMIT 1];
        lc.setConvertedStatus(convertStatus.MasterLabel);
        Database.convertLead(lc);

        // Now try to convert again via REST
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/Lead/' + testLead.Id + '/convert';
        req.httpMethod = 'POST';
        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        LeadConversionService.convertLeadREST();
        Test.stopTest();

        System.assertEquals(400, res.statusCode, 'Status code should be 400');

        Map<String, Object> responseBody = (Map<String, Object>) JSON.deserializeUntyped(res.responseBody.toString());
        System.assertEquals(false, responseBody.get('success'), 'Conversion should fail');
        System.assert(responseBody.get('message').toString().contains('already converted'),
                     'Error message should indicate lead is already converted');
    }

    /**
     * Test successful lead conversion via Flow (InvocableMethod)
     */
    @isTest
    static void testFlowConversionSuccess() {
        Lead testLead = [SELECT Id FROM Lead LIMIT 1];

        LeadConversionService.LeadConversionRequest request = new LeadConversionService.LeadConversionRequest();
        request.leadId = testLead.Id;
        request.createOpportunity = true;
        request.opportunityName = 'Test Opportunity';

        Test.startTest();
        List<LeadConversionService.LeadConversionResult> results =
            LeadConversionService.convertLeadFlow(new List<LeadConversionService.LeadConversionRequest>{request});
        Test.stopTest();

        System.assertEquals(1, results.size(), 'Should return one result');
        LeadConversionService.LeadConversionResult result = results[0];

        System.assertEquals(true, result.success, 'Conversion should be successful');
        System.assertNotEquals(null, result.accountId, 'Account ID should be returned');
        System.assertNotEquals(null, result.contactId, 'Contact ID should be returned');
        System.assertNotEquals(null, result.opportunityId, 'Opportunity ID should be returned');

        // Verify opportunity was created with correct name
        Opportunity opp = [SELECT Name FROM Opportunity WHERE Id = :result.opportunityId];
        System.assertEquals('Test Opportunity', opp.Name, 'Opportunity name should match');
    }

    /**
     * Test Flow conversion with existing account
     */
    @isTest
    static void testFlowConversionWithExistingAccount() {
        Lead testLead = [SELECT Id FROM Lead LIMIT 1];
        Account existingAccount = [SELECT Id FROM Account WHERE Name = 'Existing Test Account' LIMIT 1];

        LeadConversionService.LeadConversionRequest request = new LeadConversionService.LeadConversionRequest();
        request.leadId = testLead.Id;
        request.accountId = existingAccount.Id;
        request.createOpportunity = false;

        Test.startTest();
        List<LeadConversionService.LeadConversionResult> results =
            LeadConversionService.convertLeadFlow(new List<LeadConversionService.LeadConversionRequest>{request});
        Test.stopTest();

        LeadConversionService.LeadConversionResult result = results[0];

        System.assertEquals(true, result.success, 'Conversion should be successful');
        System.assertEquals(existingAccount.Id, result.accountId, 'Should use existing account');
        System.assertNotEquals(null, result.contactId, 'Contact ID should be returned');
        System.assertEquals(null, result.opportunityId, 'Opportunity should not be created');
    }

    /**
     * Test Flow conversion with error handling
     */
    @isTest
    static void testFlowConversionError() {
        LeadConversionService.LeadConversionRequest request = new LeadConversionService.LeadConversionRequest();
        request.leadId = '00Q000000000000AAA'; // Invalid ID

        Test.startTest();
        List<LeadConversionService.LeadConversionResult> results =
            LeadConversionService.convertLeadFlow(new List<LeadConversionService.LeadConversionRequest>{request});
        Test.stopTest();

        LeadConversionService.LeadConversionResult result = results[0];

        System.assertEquals(false, result.success, 'Conversion should fail');
        System.assertNotEquals(null, result.errorMessage, 'Error message should be provided');
    }

    /**
     * Test bulk Flow conversion
     */
    @isTest
    static void testFlowBulkConversion() {
        List<Lead> testLeads = [SELECT Id FROM Lead];
        List<LeadConversionService.LeadConversionRequest> requests = new List<LeadConversionService.LeadConversionRequest>();

        for(Lead l : testLeads) {
            LeadConversionService.LeadConversionRequest request = new LeadConversionService.LeadConversionRequest();
            request.leadId = l.Id;
            request.createOpportunity = true;
            requests.add(request);
        }

        Test.startTest();
        List<LeadConversionService.LeadConversionResult> results = LeadConversionService.convertLeadFlow(requests);
        Test.stopTest();

        System.assertEquals(testLeads.size(), results.size(), 'Should return result for each request');

        for(LeadConversionService.LeadConversionResult result : results) {
            System.assertEquals(true, result.success, 'All conversions should be successful');
        }

        // Verify all leads are converted
        List<Lead> convertedLeads = [SELECT IsConverted FROM Lead WHERE Id IN :testLeads];
        for(Lead l : convertedLeads) {
            System.assert(l.IsConverted, 'All leads should be converted');
        }
    }

    /**
     * Test custom exception class
     */
    @isTest
    static void testLeadConversionException() {
        Boolean exceptionThrown = false;
        try {
            throw new LeadConversionService.LeadConversionException('Test exception');
        } catch(LeadConversionService.LeadConversionException e) {
            exceptionThrown = true;
            System.assertEquals('Test exception', e.getMessage(), 'Exception message should match');
        }
        System.assert(exceptionThrown, 'Exception should be thrown');
    }
}