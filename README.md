# Salesforce Lead Conversion Service

A robust Apex service that provides both REST API and Flow-invocable methods for lead conversion in Salesforce. This service can be deployed to any Salesforce org and provides flexible lead conversion capabilities.

## Features

- **Dual Interface**: Works as both a REST API endpoint and a Flow-invocable action
- **Error Handling**: Comprehensive error handling with appropriate HTTP status codes
- **Flow Builder Compatible**: Can be invoked directly from Salesforce Flow Builder
- **Bulk Processing**: Supports bulk lead conversion through Flow
- **Flexible Options**: Support for existing account attachment and opportunity creation control

## Installation

### Deploy to Oxycell or any Salesforce org

```bash
# Clone the repository
git clone https://github.com/yourusername/salesforce-lead-conversion.git
cd salesforce-lead-conversion

# Deploy using Salesforce CLI
sf project deploy start --source-dir force-app --target-org Oxycell

# Or using the older sfdx command
sfdx force:source:deploy -p force-app -u Oxycell
```

### Run Tests

```bash
# Run all tests
sf apex test run --target-org Oxycell --test-level RunLocalTests --wait 10

# Run specific test class
sf apex test run --target-org Oxycell --class-names LeadConversionServiceTest --wait 10
```

## Usage

### 1. REST API Usage

The service exposes a REST endpoint for external systems to convert leads.

**Endpoint**: `POST /services/apexrest/Lead/{leadId}/convert`

**Example cURL Request**:
```bash
curl -X POST \
  https://your-instance.salesforce.com/services/apexrest/Lead/00Q1234567890ABC/convert \
  -H 'Authorization: Bearer YOUR_SESSION_ID' \
  -H 'Content-Type: application/json'
```

**Success Response** (200 OK):
```json
{
  "success": true,
  "accountId": "001XX000003DHPh",
  "contactId": "003XX000003DHPi",
  "opportunityId": "006XX000003DHPj"
}
```

**Error Response** (400/404/500):
```json
{
  "success": false,
  "errorCode": "CONVERSION_ERROR",
  "message": "Lead is already converted"
}
```

### 2. Salesforce Flow Usage

The service can be invoked directly from Flow Builder as an Apex Action.

#### Setting up in Flow Builder:

1. Create a new Flow (Screen Flow or Autolaunched Flow)
2. Add an Action element
3. Search for "Convert Lead" in the Apex Actions
4. Configure the inputs:
   - **Lead ID** (Required): The ID of the lead to convert
   - **Account ID** (Optional): Existing account to attach the contact to
   - **Create Opportunity** (Optional): Whether to create an opportunity
   - **Opportunity Name** (Optional): Custom name for the opportunity

#### Flow Input Variables:
- `leadId` (Text, Required)
- `accountId` (Text, Optional)
- `createOpportunity` (Boolean, Default: true)
- `opportunityName` (Text, Optional)

#### Flow Output Variables:
- `success` (Boolean)
- `leadId` (Text)
- `accountId` (Text)
- `contactId` (Text)
- `opportunityId` (Text)
- `errorMessage` (Text)

### 3. Apex Code Usage

```apex
// Single lead conversion
LeadConversionService.LeadConversionRequest request = new LeadConversionService.LeadConversionRequest();
request.leadId = '00Q1234567890ABC';
request.createOpportunity = true;
request.opportunityName = 'New Opportunity';

List<LeadConversionService.LeadConversionResult> results =
    LeadConversionService.convertLeadFlow(new List<LeadConversionService.LeadConversionRequest>{request});

LeadConversionService.LeadConversionResult result = results[0];
if(result.success) {
    System.debug('Account ID: ' + result.accountId);
    System.debug('Contact ID: ' + result.contactId);
    System.debug('Opportunity ID: ' + result.opportunityId);
} else {
    System.debug('Error: ' + result.errorMessage);
}
```

## API Reference

### LeadConversionRequest (Input)

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| leadId | String | Yes | ID of the Lead to convert |
| accountId | String | No | Existing Account ID to attach Contact to |
| createOpportunity | Boolean | No | Whether to create an Opportunity (default: true) |
| opportunityName | String | No | Custom name for the Opportunity |

### LeadConversionResult (Output)

| Field | Type | Description |
|-------|------|-------------|
| success | Boolean | Whether the conversion was successful |
| leadId | String | ID of the converted Lead |
| accountId | String | ID of the created/linked Account |
| contactId | String | ID of the created Contact |
| opportunityId | String | ID of the created Opportunity (if applicable) |
| errorMessage | String | Error message if conversion failed |

## Error Handling

The service handles various error scenarios:

- **400 Bad Request**: Invalid input, lead already converted
- **404 Not Found**: Lead ID not found
- **403 Forbidden**: Insufficient access rights
- **500 Internal Server Error**: Unexpected errors

## Testing

The service includes comprehensive test coverage with `LeadConversionServiceTest`:

- REST API success scenarios
- REST API error scenarios
- Flow invocable success scenarios
- Flow invocable error scenarios
- Bulk conversion testing
- Edge case handling

## Security Considerations

- Uses `with sharing` keyword to respect org sharing rules
- Validates lead existence and conversion status before processing
- Proper error handling prevents sensitive data exposure
- Follows Salesforce security best practices

## License

MIT

## Contributing

Pull requests are welcome. For major changes, please open an issue first to discuss what you would like to change.

## Support

For issues or questions, please open an issue in the GitHub repository.