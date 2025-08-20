# NOWPayments Payment Debug Guide

## Problem Analysis

The issue you're experiencing is that the NOWPayments payment page shows "No matches were found for your query" when users are redirected to the payment URL. This indicates that:

1. **Payment Creation Issue**: The payment is not being created properly with the correct parameters
2. **Currency Support Issue**: The currency being used might not be supported by NOWPayments
3. **API Configuration Issue**: The API credentials or configuration might be incorrect

## Debugging Steps

### Step 1: Test API Connection
```bash
# Test NOWPayments API connection
curl -X GET "http://localhost:8000/nowpayments-test"
```

This will show:
- API connection status
- Available currencies
- Test payment creation

### Step 2: Test Payment Creation
```bash
# Test payment creation with debugging
curl -X POST "http://localhost:8000/test-payment-creation" \
  -H "Content-Type: application/json"
```

This will show:
- Supported currencies
- Payment creation response
- Payment details from API
- URL accessibility test

### Step 3: Check Available Currencies
```bash
# Get available currencies from NOWPayments
curl -X GET "http://localhost:8000/currencies"
```

### Step 4: Test Specific Payment
```bash
# Test a specific payment ID (replace PAYMENT_ID)
curl -X GET "http://localhost:8000/test-nowpayments-payment/PAYMENT_ID"
```

## Common Issues and Solutions

### Issue 1: "No matches were found for your query"

**Cause**: The payment is not properly configured with supported currencies or parameters.

**Solutions**:
1. **Check Currency Support**: Ensure the currency is supported by NOWPayments
2. **Use Correct Currency Format**: Use the exact currency codes (e.g., "btc", "eth", "usdterc20")
3. **Add Required Fields**: Include all required fields in the payment creation

### Issue 2: Payment Creation Fails

**Cause**: API credentials or configuration issues.

**Solutions**:
1. **Verify API Key**: Check if the NOWPayments API key is correct
2. **Check API URL**: Ensure you're using the correct API endpoint
3. **Test API Connection**: Use the test endpoint to verify connectivity

### Issue 3: Payment URL Not Accessible

**Cause**: The payment URL format or payment ID is incorrect.

**Solutions**:
1. **Use Correct URL Format**: Use `https://app.nowpayments.io/payment?iid={payment_id}`
2. **Verify Payment ID**: Ensure the payment ID is valid and exists
3. **Check Payment Status**: Verify the payment is in the correct status

## Debugging Commands

### 1. Check API Status
```bash
curl -X GET "http://localhost:8000/nowpayments-test"
```

Expected Response:
```json
{
  "status": "1",
  "message": "NOWPayments API test completed",
  "api_status": "Connected",
  "available_currencies": {
    "currencies": ["btc", "eth", "usdterc20", ...]
  },
  "test_payment": {
    "payment_id": "1234567890",
    "payment_url": "https://app.nowpayments.io/payment?iid=1234567890"
  }
}
```

### 2. Test Payment Creation
```bash
curl -X POST "http://localhost:8000/test-payment-creation"
```

Expected Response:
```json
{
  "status": "1",
  "message": "Test payment created successfully",
  "supported_currencies": ["btc", "eth", "usdterc20", ...],
  "nowpayments_response": {
    "payment_id": "1234567890",
    "payment_url": "https://app.nowpayments.io/payment?iid=1234567890",
    "pay_address": "bc1q...",
    "pay_amount": "0.00012345",
    "pay_currency": "btc"
  },
  "payment_details": {
    "payment_id": "1234567890",
    "payment_status": "waiting",
    "pay_address": "bc1q...",
    "pay_amount": "0.00012345"
  }
}
```

### 3. Test Specific Payment
```bash
curl -X GET "http://localhost:8000/test-nowpayments-payment/PAYMENT_ID"
```

## Troubleshooting Checklist

### ✅ API Configuration
- [ ] NOWPayments API key is correct
- [ ] API URL is correct (`https://api.nowpayments.io/v1`)
- [ ] API connection is working

### ✅ Payment Creation
- [ ] Amount is greater than 0
- [ ] Currency is supported by NOWPayments
- [ ] Order ID is unique
- [ ] All required fields are provided

### ✅ Payment URL
- [ ] Payment ID is valid
- [ ] URL format is correct
- [ ] Payment status is "waiting" or "confirming"

### ✅ Currency Support
- [ ] Currency is in the supported list
- [ ] Currency format is correct (lowercase)
- [ ] Currency mapping is working

## Common Currency Codes

| Currency | Code | Notes |
|----------|------|-------|
| Bitcoin | `btc` | Most supported |
| Ethereum | `eth` | Widely supported |
| USDT (ERC20) | `usdterc20` | Stable coin |
| USDC | `usdc` | Stable coin |
| Dogecoin | `doge` | Popular meme coin |
| Litecoin | `ltc` | Fast transactions |

## Testing Different Currencies

```bash
# Test with Bitcoin
curl -X POST "http://localhost:8000/nowpayments/create-payment" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer YOUR_TOKEN" \
  -d '{
    "price_amount": 10.0,
    "price_currency": "usd",
    "pay_currency": "btc",
    "order_description": "Test BTC payment"
  }'

# Test with Ethereum
curl -X POST "http://localhost:8000/nowpayments/create-payment" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer YOUR_TOKEN" \
  -d '{
    "price_amount": 10.0,
    "price_currency": "usd",
    "pay_currency": "eth",
    "order_description": "Test ETH payment"
  }'

# Test with USDT
curl -X POST "http://localhost:8000/nowpayments/create-payment" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer YOUR_TOKEN" \
  -d '{
    "price_amount": 10.0,
    "price_currency": "usd",
    "pay_currency": "usdterc20",
    "order_description": "Test USDT payment"
  }'
```

## Next Steps

1. **Run the debug tests** to identify the specific issue
2. **Check the logs** for detailed error messages
3. **Verify API credentials** are correct
4. **Test with different currencies** to see if it's a currency-specific issue
5. **Contact NOWPayments support** if the issue persists

## Support

If you're still experiencing issues:

1. Check the application logs for detailed error messages
2. Run the debug endpoints to get more information
3. Verify your NOWPayments API credentials
4. Test with the provided test scripts
5. Contact NOWPayments support if needed 