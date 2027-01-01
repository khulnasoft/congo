package congo

import (
	"sync"

	"github.com/khulnasoft/congo/panics"
)

// NewWaitGroup creates a new WaitGroup.
func NewWaitGroup() *WaitGroup {
	return &WaitGroup{}
}

// WaitGroup is the primary building block for scoped concurrency.
// Goroutines can be spawned in the WaitGroup with the Go method,
// and calling Wait() will ensure that each of those goroutines exits
// before continuing. Any panics in a child goroutine will be caught
// and propagated to the caller of Wait().
//
// The zero value of WaitGroup is usable, just like sync.WaitGroup.
// Also like sync.WaitGroup, it must not be copied after first use. A WaitGroup
// can be reused for another batch after Wait or WaitAndRecover returns.
//
// Tasks passed to Go must not call runtime.Goexit; like panic(nil), it is
// treated as a recovered panic because it cannot be distinguished from a nil
// panic while unwinding.
type WaitGroup struct {
	wg sync.WaitGroup
	pc panics.Catcher
	mu sync.Mutex
}

// Go spawns a new goroutine in the WaitGroup.
func (h *WaitGroup) Go(f func()) {
	h.wg.Add(1)
	go func() {
		defer h.wg.Done()
		h.pc.Try(f)
	}()
}

// Wait will block until all goroutines spawned with Go exit and will
// propagate any panics spawned in a child goroutine.
func (h *WaitGroup) Wait() {
	h.wg.Wait()

	recovered := h.recoveredAndReset()
	if recovered != nil {
		panic(recovered)
	}
}

// WaitAndRecover will block until all goroutines spawned with Go exit and
// will return a *panics.Recovered if one of the child goroutines panics.
func (h *WaitGroup) WaitAndRecover() *panics.Recovered {
	h.wg.Wait()

	return h.recoveredAndReset()
}

func (h *WaitGroup) recoveredAndReset() *panics.Recovered {
	h.mu.Lock()
	defer h.mu.Unlock()

	recovered := h.pc.Recovered()
	h.pc = panics.Catcher{}
	return recovered
}
