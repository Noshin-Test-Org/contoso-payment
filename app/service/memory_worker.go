package service

import "contoso-payment/util"

var memoryMiB = util.GetNumber(50)

// Worker pre-allocates a fixed amount of memory and holds it for the
// lifetime of the object, simulating memory pressure.
type Worker struct {
	buf []byte
}

// NewWorker allocates memoryMiB mebibytes of memory and retains it.
func NewWorker() *Worker {
	buf := make([]byte, memoryMiB*1024*1024)
	// Touch every page so the OS actually commits the physical memory.
	for i := range buf {
		buf[i] = 1
	}
	return &Worker{buf: buf}
}

// Touch rewrites every page of the buffer to keep it resident in physical
// memory (working set). Without periodic writes, the Go runtime may advise
// the kernel that GC-scanned pages are reclaimable (MADV_FREE/DONTNEED),
// causing them to drop out of working_set_bytes even though the virtual
// address space is still reserved.
func (w *Worker) Touch() {
	for i := range w.buf {
		w.buf[i]++
	}
}
