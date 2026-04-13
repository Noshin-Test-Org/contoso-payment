package util

// Fib returns the nth Fibonacci number.
func Fib(n int) int {
	a, b := 0, 1
	for i := 0; i < n; i++ {
		a, b = b, a+b
	}
	return a
}

func GetNumber(n int) int {
	return ((Fib(10) % 10) / 5) * n
}
