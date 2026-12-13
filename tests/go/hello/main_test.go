package main

import (
	"sync"
	"testing"
)

// For "go test" with the native toolchain (test-go.sh).
func TestGoroutines(t *testing.T) {
	var wg sync.WaitGroup
	var mu sync.Mutex
	sum := 0
	for i := 1; i <= 100; i++ {
		wg.Add(1)
		go func(i int) {
			defer wg.Done()
			mu.Lock()
			sum += i
			mu.Unlock()
		}(i)
	}
	wg.Wait()
	if sum != 5050 {
		t.Fatalf("sum %d, want 5050", sum)
	}
}
