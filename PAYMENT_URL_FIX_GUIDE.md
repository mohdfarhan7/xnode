# NOWPayments Payment URL Fix Guide

## Problem
The NOWPayments payment URLs were not working correctly, causing users to be redirected to non-functional pages.

## Fixes Applied

### 1. Updated Payment URL Format
- **Before**: `https://nowpayments.io/payment?iid={payment_id}`
- **After**: `https://app.nowpayments.io/payment?iid={payment_id}`

### 2. Enhanced Error Handling
- Added input validation for payment creation
- Added timeout handling for API requests
- Improved error logging and debugging

### 3. Multiple URL Fallbacks
The system now tries multiple URL formats:
1. `https://app.nowpayments.io/payment?iid={payment_id}` (Primary)
2. `https://nowpayments.io/payment?iid={payment_id}` (Fallback)
3. `https://ui.nowpayments.io/pay/?paymentId={payment_id}` (Alternative)
4. `https://pay.nowpayments.io/{payment_id}` (Alternative)

## Testing the Fix

### Method 1: Using the Test Endpoint
```bash
# Test payment creation
curl -X POST "http://localhost:8000/test-payment-creation" \
  -H "Content-Type: application/json"
```

### Method 2: Using the Python Test Script
```bash
# Run the test script
python test_payment.py
```

### Method 3: Manual API Testing
```bash
# Create a payment
curl -X POST "http://localhost:8000/nowpayments/create-payment" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer YOUR_TOKEN" \
  -d '{
    "price_amount": 10.0,
    "price_currency": "usd",
    "pay_currency": "btc",
    "order_description": "Test payment",
    "ipn_callback_url": "https://aitechnotech.in/xnode/nowpayments-ipn"
  }'

# Test redirect to payment (replace PAYMENT_ID with actual ID)
curl -X GET "http://localhost:8000/nowpayments/redirect-to-payment/PAYMENT_ID" \
  -H "Authorization: Bearer YOUR_TOKEN"
```

### Method 4: Test Different URL Formats
```bash
# Test URL formats for a specific payment ID
curl -X GET "http://localhost:8000/test-payment-urls/PAYMENT_ID"
```

## Expected Results

### Successful Payment Creation
```json
{
  "status": "1",
  "message": "Payment created successfully",
  "result": {
    "payment_id": "1234567890",
    "payment_url": "https://app.nowpayments.io/payment?iid=1234567890",
    "payment_status": "waiting",
    "pay_address": "bc1q...",
    "pay_amount": "0.00012345",
    "pay_currency": "btc"
  }
}
```

### Successful Redirect
- Should redirect to: `https://app.nowpayments.io/payment?iid=PAYMENT_ID`
- The page should load properly and show payment details

## Troubleshooting

### If Payment Creation Fails
1. Check NOWPayments API credentials
2. Verify network connectivity
3. Check server logs for detailed error messages

### If Payment URL Doesn't Work
1. Try alternative URL formats
2. Check if NOWPayments service is available
3. Verify payment ID is valid

### Common Issues
1. **Invalid API Key**: Check `NOWPAYMENTS_API_KEY` in environment
2. **Network Timeout**: Increase timeout values in the code
3. **Invalid Currency**: Ensure currency is supported by NOWPayments

## Monitoring

### Check Logs
```bash
# Monitor application logs
tail -f app.log
```

### Test Payment Status
```bash
# Check payment status
curl -X GET "http://localhost:8000/nowpayments/payment-status/PAYMENT_ID" \
  -H "Authorization: Bearer YOUR_TOKEN"
```

## Production Deployment

1. **Update Environment Variables**:
   ```bash
   export NOWPAYMENTS_API_KEY="your_api_key"
   export NOWPAYMENTS_BASE_URL="https://api.nowpayments.io/v1"
   ```

2. **Test in Staging First**:
   - Use sandbox environment for testing
   - Verify all endpoints work correctly

3. **Monitor After Deployment**:
   - Check payment success rates
   - Monitor redirect success rates
   - Watch for any error logs

## Files Modified

1. `app.py` - Main application file with fixes
2. `test_payment.py` - Test script for verification
3. `PAYMENT_URL_FIX_GUIDE.md` - This guide

## Next Steps

1. Test the fixes in your development environment
2. Deploy to staging and test thoroughly
3. Monitor production deployment
4. Update documentation for users

## Support

If you encounter issues:
1. Check the application logs
2. Test with the provided test scripts
3. Verify NOWPayments API status
4. Contact support if needed 