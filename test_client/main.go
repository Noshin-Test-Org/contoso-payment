package main

import (
	"bytes"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"time"
)

const baseURL = "http://localhost:8080"

type PaymentRequest struct {
	Amount      int64          `json:"amount"`
	Currency    string         `json:"currency"`
	Description string         `json:"description,omitempty"`
	Metadata    map[string]any `json:"metadata,omitempty"`
}

type PaymentResponse struct {
	ID       int64  `json:"id"`
	Amount   int64  `json:"amount"`
	Currency string `json:"currency"`
	Status   string `json:"status"`
	Message  string `json:"message,omitempty"`
}

type Payment struct {
	ID                int64          `json:"id"`
	Amount            int64          `json:"amount"`
	Currency          string         `json:"currency"`
	Status            string         `json:"status"`
	ProcessorResponse map[string]any `json:"processor_response"`
	Metadata          map[string]any `json:"metadata"`
	GCSFileReference  string         `json:"gcs_file_reference,omitempty"`
	CreatedAt         time.Time      `json:"created_at"`
	UpdatedAt         time.Time      `json:"updated_at"`
}

type ListPaymentsResponse struct {
	Payments []*Payment `json:"payments"`
	Limit    int        `json:"limit"`
	Offset   int        `json:"offset"`
	Count    int        `json:"count"`
}

type ErrorResponse struct {
	Error struct {
		Type    string `json:"type"`
		Message string `json:"message"`
		Details string `json:"details,omitempty"`
	} `json:"error"`
}

func main() {
	fmt.Println("🚀 Payment API Test Client")
	fmt.Println("===================================================")
	fmt.Println()

	// Test 1: Health Check
	testHealthCheck()

	// Test 2: Create a successful payment
	paymentID := testMakePayment()

	// Test 3: Get payment by ID
	if paymentID > 0 {
		testGetPayment(paymentID)
	}

	// Test 4: Create another payment
	testMakePayment2()

	// Test 5: List all payments
	testListPayments()

	// // Test 6: Test invalid payment (negative amount)
	// testInvalidPayment()

	// // Test 7: Test invalid currency
	// testInvalidCurrency()

	// // Test 8: Get non-existent payment
	// testGetNonExistentPayment()

	fmt.Println()
	fmt.Println("✅ All tests completed!")
}

func testHealthCheck() {
	fmt.Println("📋 Test 1: Health Check")
	fmt.Println("---------------------------------------------------")

	resp, err := http.Get(baseURL + "/healthz")
	if err != nil {
		fmt.Printf("❌ Error: %v\n\n", err)
		return
	}
	defer resp.Body.Close()

	body, _ := io.ReadAll(resp.Body)
	fmt.Printf("Status: %d\n", resp.StatusCode)
	fmt.Printf("Response: %s\n\n", string(body))
}

func testMakePayment() int64 {
	fmt.Println("💳 Test 2: Make Payment (Valid USD Payment)")
	fmt.Println("---------------------------------------------------")

	payment := PaymentRequest{
		Amount:      1000, // $10.00
		Currency:    "USD",
		Description: "Test payment from Go client",
		Metadata: map[string]any{
			"customer_id": "cust_12345",
			"order_id":    "ord_67890",
		},
	}

	return makePaymentRequest(payment)
}

func testMakePayment2() int64 {
	fmt.Println("💳 Test 4: Make Payment (EUR Payment)")
	fmt.Println("---------------------------------------------------")

	payment := PaymentRequest{
		Amount:      5000, // €50.00
		Currency:    "EUR",
		Description: "Another test payment",
		Metadata: map[string]any{
			"customer_id": "cust_98765",
		},
	}

	return makePaymentRequest(payment)
}

func makePaymentRequest(payment PaymentRequest) int64 {
	jsonData, _ := json.Marshal(payment)
	fmt.Printf("Request: %s\n", string(jsonData))

	resp, err := http.Post(baseURL+"/make-payment", "application/json", bytes.NewBuffer(jsonData))
	if err != nil {
		fmt.Printf("❌ Error: %v\n\n", err)
		return 0
	}
	defer resp.Body.Close()

	body, _ := io.ReadAll(resp.Body)
	fmt.Printf("Status: %d\n", resp.StatusCode)

	if resp.StatusCode == http.StatusOK {
		var paymentResp PaymentResponse
		json.Unmarshal(body, &paymentResp)
		fmt.Printf("Response: %s\n", string(body))
		fmt.Printf("✅ Payment created with ID: %d, Status: %s\n\n", paymentResp.ID, paymentResp.Status)
		return paymentResp.ID
	} else {
		fmt.Printf("❌ Response: %s\n\n", string(body))
		return 0
	}
}

func testGetPayment(id int64) {
	fmt.Printf("🔍 Test 3: Get Payment (ID: %d)\n", id)
	fmt.Println("---------------------------------------------------")

	resp, err := http.Get(fmt.Sprintf("%s/payments/%d", baseURL, id))
	if err != nil {
		fmt.Printf("❌ Error: %v\n\n", err)
		return
	}
	defer resp.Body.Close()

	body, _ := io.ReadAll(resp.Body)
	fmt.Printf("Status: %d\n", resp.StatusCode)

	if resp.StatusCode == http.StatusOK {
		var payment Payment
		json.Unmarshal(body, &payment)
		prettyJSON, _ := json.MarshalIndent(payment, "", "  ")
		fmt.Printf("Response:\n%s\n", string(prettyJSON))
		fmt.Printf("✅ Payment retrieved: Amount=%d %s, Status=%s\n\n", payment.Amount, payment.Currency, payment.Status)
	} else {
		fmt.Printf("❌ Response: %s\n\n", string(body))
	}
}

func testListPayments() {
	fmt.Println("📋 Test 5: List Payments")
	fmt.Println("---------------------------------------------------")

	resp, err := http.Get(baseURL + "/payments?limit=10&offset=0")
	if err != nil {
		fmt.Printf("❌ Error: %v\n\n", err)
		return
	}
	defer resp.Body.Close()

	body, _ := io.ReadAll(resp.Body)
	fmt.Printf("Status: %d\n", resp.StatusCode)

	if resp.StatusCode == http.StatusOK {
		var listResp ListPaymentsResponse
		json.Unmarshal(body, &listResp)
		fmt.Printf("✅ Found %d payments (limit=%d, offset=%d)\n", listResp.Count, listResp.Limit, listResp.Offset)
		for _, payment := range listResp.Payments {
			fmt.Printf("  - ID: %d, Amount: %d %s, Status: %s\n",
				payment.ID, payment.Amount, payment.Currency, payment.Status)
		}
		fmt.Println()
	} else {
		fmt.Printf("❌ Response: %s\n\n", string(body))
	}
}

func testInvalidPayment() {
	fmt.Println("❌ Test 6: Invalid Payment (Negative Amount)")
	fmt.Println("---------------------------------------------------")

	payment := PaymentRequest{
		Amount:   -1000,
		Currency: "USD",
	}

	jsonData, _ := json.Marshal(payment)
	fmt.Printf("Request: %s\n", string(jsonData))

	resp, err := http.Post(baseURL+"/make-payment", "application/json", bytes.NewBuffer(jsonData))
	if err != nil {
		fmt.Printf("❌ Error: %v\n\n", err)
		return
	}
	defer resp.Body.Close()

	body, _ := io.ReadAll(resp.Body)
	fmt.Printf("Status: %d (Expected: 400)\n", resp.StatusCode)

	if resp.StatusCode == http.StatusBadRequest {
		var errorResp ErrorResponse
		json.Unmarshal(body, &errorResp)
		fmt.Printf("✅ Correctly rejected: %s - %s\n\n", errorResp.Error.Type, errorResp.Error.Message)
	} else {
		fmt.Printf("Response: %s\n\n", string(body))
	}
}

func testInvalidCurrency() {
	fmt.Println("❌ Test 7: Invalid Payment (Invalid Currency)")
	fmt.Println("---------------------------------------------------")

	payment := PaymentRequest{
		Amount:   1000,
		Currency: "US", // Invalid: must be 3 characters
	}

	jsonData, _ := json.Marshal(payment)
	fmt.Printf("Request: %s\n", string(jsonData))

	resp, err := http.Post(baseURL+"/make-payment", "application/json", bytes.NewBuffer(jsonData))
	if err != nil {
		fmt.Printf("❌ Error: %v\n\n", err)
		return
	}
	defer resp.Body.Close()

	body, _ := io.ReadAll(resp.Body)
	fmt.Printf("Status: %d (Expected: 400)\n", resp.StatusCode)

	if resp.StatusCode == http.StatusBadRequest {
		var errorResp ErrorResponse
		json.Unmarshal(body, &errorResp)
		fmt.Printf("✅ Correctly rejected: %s - %s\n\n", errorResp.Error.Type, errorResp.Error.Message)
	} else {
		fmt.Printf("Response: %s\n\n", string(body))
	}
}

func testGetNonExistentPayment() {
	fmt.Println("🔍 Test 8: Get Non-Existent Payment")
	fmt.Println("---------------------------------------------------")

	resp, err := http.Get(fmt.Sprintf("%s/payments/%d", baseURL, 99999))
	if err != nil {
		fmt.Printf("❌ Error: %v\n\n", err)
		return
	}
	defer resp.Body.Close()

	body, _ := io.ReadAll(resp.Body)
	fmt.Printf("Status: %d (Expected: 404)\n", resp.StatusCode)

	if resp.StatusCode == http.StatusNotFound {
		var errorResp ErrorResponse
		json.Unmarshal(body, &errorResp)
		fmt.Printf("✅ Correctly returned 404: %s - %s\n\n", errorResp.Error.Type, errorResp.Error.Message)
	} else {
		fmt.Printf("Response: %s\n\n", string(body))
	}
}
