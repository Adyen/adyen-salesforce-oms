@IsTest
private class AdyenPaymentUtilityTest {
    @IsTest
    private static void createModificationRequestTest() {
        //given
        CommercePayments.CaptureRequest captureRequest;
        String currencyCode = 'USD';
        Double price; // request comes as Double value
        Adyen_Adapter__mdt adyenAdapterMdt = AdyenPaymentUtility.retrieveAdapterByDeveloperName(AdyenConstants.DEFAULT_ADAPTER_NAME);
        Decimal expectedPrice;
        CheckoutCaptureRequest modificationRequest;
        for (Integer i = 0; i < 10; i++) {
            price = 100.90 + (0.01 * i);
            captureRequest = new CommercePayments.CaptureRequest(price, null);
            // when
            modificationRequest = (CheckoutCaptureRequest)AdyenPaymentUtility.createModificationRequest(captureRequest, currencyCode, adyenAdapterMdt);
            // then
            expectedPrice = 100 * Decimal.valueOf(price);
            Assert.areEqual(expectedPrice.longValue(), modificationRequest.amount.value, TestDataFactory.ASSERT_PRICE_MESSAGE + price);
        }
        // given 3 decimals currency
        currencyCode = 'JOD';
        for (Integer i = 0; i < 10; i++) {
            price = 100.990 + (0.001 * i);
            captureRequest = new CommercePayments.CaptureRequest(price, null);
            // when
            modificationRequest = (CheckoutCaptureRequest)AdyenPaymentUtility.createModificationRequest(captureRequest, currencyCode, adyenAdapterMdt);
            // then
            expectedPrice = 1000 * Decimal.valueOf(price);
            Assert.areEqual(expectedPrice.longValue(), modificationRequest.amount.value, TestDataFactory.ASSERT_PRICE_MESSAGE + price);
        }
        // given no decimals currency
        currencyCode = 'JPY';
        for (Integer i = 0; i < 10; i++) {
            price = 100990 + i;
            captureRequest = new CommercePayments.CaptureRequest(price, null);
            // when
            modificationRequest = (CheckoutCaptureRequest)AdyenPaymentUtility.createModificationRequest(captureRequest, currencyCode, adyenAdapterMdt);
            // then
            expectedPrice = Decimal.valueOf(price);
            Assert.areEqual(expectedPrice.longValue(), modificationRequest.amount.value, TestDataFactory.ASSERT_PRICE_MESSAGE + price);
        }
        // given more decimals than necessary
        currencyCode = 'EUR';
        for (Integer i = 0; i < 10; i++) {
            price = 10.990 + (0.001 * i);
            captureRequest = new CommercePayments.CaptureRequest(price, null);
            // when
            modificationRequest = (CheckoutCaptureRequest)AdyenPaymentUtility.createModificationRequest(captureRequest, currencyCode, adyenAdapterMdt);
            // then
            expectedPrice = 100 * Decimal.valueOf(price);
            Assert.areEqual(expectedPrice.longValue(), modificationRequest.amount.value, TestDataFactory.ASSERT_PRICE_MESSAGE + price);
        }
        // checking other properties
        Assert.areEqual(currencyCode, modificationRequest.amount.currency_x);
        Assert.areEqual(adyenAdapterMdt.Merchant_Account__c, modificationRequest.getMerchantAccount());
        Assert.areEqual(adyenAdapterMdt.System_Integrator_Name__c, modificationRequest.getApplicationInfo().externalPlatform.integrator);
    }

    @IsTest(SeeAllData=true) // for ConnectApi use only
    static void addInvoiceData() {
        Integer productPrice = 100;
        Integer taxValue = 5;
        Decimal percentage = Decimal.valueOf(taxValue)/Decimal.valueOf(productPrice).setScale(4, RoundingMode.HALF_UP);
        OrderPaymentSummary orderPaySum = createInvoiceAndRelatedRecords(productPrice, taxValue);
        Id invoiceId = [SELECT Id FROM Invoice WHERE ReferenceEntityId = :orderPaySum.OrderSummaryId].Id;

        Test.startTest();
        List<LineItem> lineItems = AdyenPaymentUtility.addInvoiceData(invoiceId);
        Test.stopTest();

        Assert.areEqual(1, lineItems.size());
        Assert.areEqual(taxValue*100, lineItems[0].taxAmount);
        Assert.areEqual(Integer.valueOf(percentage*10000), lineItems[0].taxPercentage);
        Assert.areEqual(productPrice*100, lineItems[0].amountExcludingTax);
        Assert.areEqual((productPrice+taxValue)*100, lineItems[0].amountIncludingTax);
    }

    @IsTest(SeeAllData=true) // for ConnectApi use only
    static void addCreditMemoDataTest() {
        Integer productPrice = 100;
        Integer taxValue = 5;
        Decimal percentage = Decimal.valueOf(taxValue)/Decimal.valueOf(productPrice).setScale(4, RoundingMode.HALF_UP);
        OrderPaymentSummary orderPaySum = createInvoiceAndRelatedRecords(productPrice, taxValue);
        createCreditMemoAndRelatedRecords(orderPaySum.OrderSummaryId);

        Test.startTest();
        List<LineItem> lineItems = AdyenPaymentUtility.addCreditMemoData(orderPaySum.OrderSummaryId, (productPrice+taxValue)*100);
        Test.stopTest();

        Assert.areEqual(1, lineItems.size());
        Assert.areEqual(taxValue*100, lineItems[0].taxAmount);
        Assert.areEqual(Integer.valueOf(percentage*10000), lineItems[0].taxPercentage);
        Assert.areEqual(productPrice*100, lineItems[0].amountExcludingTax);
        Assert.areEqual((productPrice+taxValue)*100, lineItems[0].amountIncludingTax);
    }

    @IsTest
    static void getRefundLineItemsSecondRefundTest() {
        // Given a refunded credit memo and an open one with two lines
        List<CreditMemoLine> creditMemoLines = new List<CreditMemoLine>{
            createCreditMemoLine(1, 0, 120), createCreditMemoLine(2, 12, 7), createCreditMemoLine(2, 12, 5)
        };

        // When
        List<LineItem> lineItems = AdyenPaymentUtility.getRefundLineItems(creditMemoLines, 1200);

        // Then
        Assert.areEqual(2, lineItems.size());
        Assert.areEqual(700, lineItems[0].amountIncludingTax);
        Assert.areEqual(500, lineItems[1].amountIncludingTax);
    }

    @IsTest
    static void getRefundLineItemsUndecidedTest() {
        // Given
        List<CreditMemoLine> oneOpen = new List<CreditMemoLine>{createCreditMemoLine(1, 0, 120), createCreditMemoLine(2, 12, 12)};
        List<CreditMemoLine> twoOpen = new List<CreditMemoLine>{createCreditMemoLine(1, 0, 120), createCreditMemoLine(2, 7, 7), createCreditMemoLine(3, 5, 5)};
        List<CreditMemoLine> noneOpen = new List<CreditMemoLine>{createCreditMemoLine(1, 0, 120), createCreditMemoLine(2, 0, 12)};

        // Then all lines are returned
        Assert.areEqual(2, AdyenPaymentUtility.getRefundLineItems(oneOpen, 1000).size(), 'refund amount differs from the credit memo');
        Assert.areEqual(3, AdyenPaymentUtility.getRefundLineItems(twoOpen, 1200).size(), 'two credit memos have a balance left');
        Assert.areEqual(2, AdyenPaymentUtility.getRefundLineItems(noneOpen, 1200).size(), 'no credit memo has a balance left');
    }

    @IsTest(SeeAllData=true) // for ConnectApi use only
    static void addInvoiceDataNoTaxTest() {
        Integer productPrice = 100;
        OrderPaymentSummary orderPaySum = createInvoiceAndRelatedRecords(productPrice, 0);
        Id invoiceId = [SELECT Id FROM Invoice WHERE ReferenceEntityId = :orderPaySum.OrderSummaryId].Id;

        Test.startTest();
        List<LineItem> lineItems = AdyenPaymentUtility.addInvoiceData(invoiceId);
        Test.stopTest();

        Assert.areEqual(0, lineItems[0].taxAmount);
        Assert.areEqual(0, lineItems[0].taxPercentage);
    }

    @IsTest(SeeAllData=true) // for ConnectApi use only
    static void getReferenceTest() {
        // given
        OrderPaymentSummary orderPaySum = createInvoiceAndRelatedRecords(100, 5);
        PaymentAuthorization payAuth = [
            SELECT Id
            FROM PaymentAuthorization
            WHERE OrderPaymentSummaryId = :orderPaySum.Id
        ];
        FulfillmentOrder fulfillmentOrder = [
            SELECT FulfillmentOrderNumber, InvoiceId, GrandTotalAmount
            FROM FulfillmentOrder
            WHERE OrderSummaryId = :orderPaySum.OrderSummaryId
        ];
        CommercePayments.CaptureRequest captureRequest = new CommercePayments.CaptureRequest(Double.valueOf(fulfillmentOrder.GrandTotalAmount), payAuth.Id);
        captureRequest.additionalData = new Map<String,String>();
        captureRequest.additionalData.put('invoiceId', fulfillmentOrder.InvoiceId);
        // when
        Test.startTest();
        String referencePayAuth = AdyenPaymentUtility.getReference(captureRequest);
        Test.stopTest();
        // then
        Assert.areEqual(fulfillmentOrder.FulfillmentOrderNumber, referencePayAuth);
    }

    @IsTest
    static void getReferenceRandomTest() {
        // given
        CommercePayments.CaptureRequest captureRequest1 = new CommercePayments.CaptureRequest(Double.valueOf(99.9), '0Xc7Q000000YFVcSAO');
        CommercePayments.CaptureRequest captureRequest2 = new CommercePayments.CaptureRequest(Double.valueOf(99.9), '0Xc7Q000000YFVcSAO');
        captureRequest2.additionalData = new Map<String,String>();
        captureRequest2.additionalData.put('invoiceId', '3tt7Q000000cJbuQAE');
        // when
        Test.startTest();
        String reference1 = AdyenPaymentUtility.getReference(captureRequest1);
        String reference2 = AdyenPaymentUtility.getReference(captureRequest2);
        Test.stopTest();
        // then
        Assert.isNotNull(reference1);
        Assert.isNotNull(reference2);
        Assert.areEqual(16, reference1.length());
        Assert.areEqual(16, reference2.length());
        Assert.areNotEqual(reference1, reference2);
    }

    @IsTest
    static void retrieveAdapterByDeveloperNameTest() {
        Assert.isNotNull(AdyenPaymentUtility.retrieveAdapterByDeveloperName(AdyenConstants.DEFAULT_ADAPTER_NAME));
        String notADeveloperName = '123';
        try {
            AdyenPaymentUtility.retrieveAdapterByDeveloperName(notADeveloperName);
            Assert.fail();
        } catch (Exception ex) {
            Assert.areEqual(ex.getMessage(), AdyenPaymentUtility.NO_ADYEN_ADAPTER_BY_NAME + notADeveloperName);
        }
    }

    @IsTest
    static void retrieveAdapterByMerchantAcctTest() {
        Adyen_Adapter__mdt adyenAdapter = AdyenPaymentUtility.retrieveAdapterByDeveloperName(AdyenConstants.DEFAULT_ADAPTER_NAME);
        Assert.isNotNull(AdyenPaymentUtility.retrieveAdapterByMerchantAcct(adyenAdapter.Merchant_Account__c));
        String notAMerchantAcct = '123';
        try {
            AdyenPaymentUtility.retrieveAdapterByMerchantAcct(notAMerchantAcct);
            Assert.fail();
        } catch (Exception ex) {
            Assert.areEqual(ex.getMessage(), AdyenPaymentUtility.NO_ADYEN_ADAPTER_BY_MERCHANT + notAMerchantAcct);
        }
    }

    @IsTest(SeeAllData=true)
    static void retrieveOrderPaymentSummaryTest() {
        Account acct = TestDataFactory.createAccount();
        insert acct;
        Order order = TestDataFactory.insertOrderAndRelatedRecords(acct.Id, 33.42, 0.96);
        OrderPaymentSummary orderPaymentSummary = TestDataFactory.createOrderSummaryRecords(order.Id);
        Assert.isNotNull(AdyenPaymentUtility.retrieveOrderPaymentSummary(orderPaymentSummary.Id));
        try {
            AdyenPaymentUtility.retrieveOrderPaymentSummary(acct.Id);
            Assert.fail();
        } catch (Exception ex) {
            Assert.areEqual(ex.getMessage(), AdyenPaymentUtility.NO_ORDER_PAY_SUM_FOUND_BY_ID + acct.Id);
        }
    }
    
    @IsTest
    static void checkIfOpenInvoiceWithoutPayAuthTest() {
        // given
        Account acct = TestDataFactory.createAccount();
        insert acct;
        CardPaymentMethod paymentMethod = TestDataFactory.createCardPaymentMethod();
        insert paymentMethod;
       	Payment payment = TestDataFactory.createPayment(acct.Id, paymentMethod.Id, null, null, null);
        payment.Adyen_Payment_Method_Variant__c = 'klarna_paynow';
        insert payment;
        
        // when
        Boolean isOpenInvoice = AdyenPaymentUtility.isOpenInvoicePayment(payment);
        
        // then
        Assert.isTrue(isOpenInvoice);
    }

    private static OrderPaymentSummary createInvoiceAndRelatedRecords(Decimal price, Decimal taxValue) {
        Account acct = TestDataFactory.createAccount();
        insert acct;
        Order order = TestDataFactory.insertOrderAndRelatedRecords(acct.Id, price, taxValue);
        OrderPaymentSummary orderPaymentSummary = TestDataFactory.createOrderSummaryRecords(order.Id);
        TestDataFactory.insertBasicPaymentRecords(acct.Id, orderPaymentSummary.Id);
        Id fulfillmentOrderId = TestDataFactory.createFulfillmentOrder(orderPaymentSummary.OrderSummaryId)[0];
        TestDataFactory.createInvoiceAndLineItems(fulfillmentOrderId);
        return orderPaymentSummary;
    }

    // Credit memo amounts are read only, so the record is built from JSON
    private static CreditMemoLine createCreditMemoLine(Integer creditMemoNumber, Decimal balance, Decimal amount) {
        String creditMemoId = CreditMemo.SObjectType.getDescribe().getKeyPrefix() + String.valueOf(creditMemoNumber).leftPad(12, '0');
        return (CreditMemoLine)JSON.deserialize(JSON.serialize(new Map<String, Object>{
            'CurrencyIsoCode' => TestDataFactory.ACTIVE_CURRENCY,
            'ChargeAmount' => amount,
            'ChargeTaxAmount' => 0,
            'ChargeAmountWithTax' => amount,
            'CreditMemoId' => creditMemoId,
            'CreditMemo' => new Map<String, Object>{'attributes' => new Map<String, String>{'type' => 'CreditMemo'}, 'Id' => creditMemoId, 'Balance' => balance},
            'Product2' => new Map<String, Object>{'attributes' => new Map<String, String>{'type' => 'Product2'}, 'Name' => 'Test Product'}
        }), CreditMemoLine.class);
    }

    private static Id createCreditMemoAndRelatedRecords(Id orderSummaryId) {
        FulfillmentOrder fulfillmentOrder = [SELECT Status FROM FulfillmentOrder WHERE OrderSummaryId = :orderSummaryId];
        fulfillmentOrder.Status = 'Fulfilled';
        update fulfillmentOrder;

        Id changeOrderId = TestDataFactory.submitReturn(orderSummaryId);
        Id creditMemoId = TestDataFactory.createCreditMemo(orderSummaryId, changeOrderId);
        return creditMemoId;
    }
}