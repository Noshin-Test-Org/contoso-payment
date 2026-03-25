package main

import (
	"fmt"
	"strings"
)

var globalCount int = 100

func main() {
	// Case 1:
	//  Function logic change, function used by multiple callers in the same service.
	//  Function logic change only fail the caller 5 hops in the call chain.
	fmt.Printf("Case 1:\n")
	Case1_5Hop()
	Case1_4Hop()
	fmt.Printf("\n")

	// Case 2:
	//  Function logic change, nothings breaks,
	//  but the change of the function semantic changes the workload’s endpoint’s semantic
	normalilzedString := NormalizeString("Hello")
	fmt.Printf("Case 2: NormalizeString(\"Hello\")=\"%s\"\n\n", normalilzedString)

	// Case 3:
	// Function logic change, nothings breaks,
	// but the change of the function side-effect changes the service’s runtime behavior.
	PrintBanner()
	fmt.Printf("Case 3: globalCount=%d after PrintBanner\n\n", globalCount)
}

func Sum(a int, b int) int {
	return a + b
}

func NormalizeString(str string) string {
	return strings.ToLower(str)
}

func PrintBanner() {
	fmt.Printf("=== A very cool banner ===\n")
}

func Case1_4Hop() {
	Hop4(1)
}

func Case1_5Hop() {
	Hop5(1)
}

func Hop5(i int) {
	Hop4(i + 1)
}

func Hop4(i int) {
	Hop3(i + 1)
}

func Hop3(i int) {
	Hop2(i + 1)
}

func Hop2(i int) {
	Hop1(i + 1)
}

func Hop1(i int) {
	if i >= 5 {
		fmt.Printf("i=%d, Sum(2,3)=%d\n", i, Sum(2, 3))
	} else {
		fmt.Printf("i=%d. Do NOT call Sum(a,b)\n", i)
	}
}
