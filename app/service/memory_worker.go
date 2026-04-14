package service

import "crypto/sha256"

// Worker pre-allocates a fixed amount of memory and holds it for the
// lifetime of the object, simulating memory pressure.
type Worker struct {
	buf           []byte
	SleepMs       int
	CPUIterations int
}

// NewWorker allocates memoryMiB mebibytes of memory and retains it.
func NewWorker(memoryMiB, sleepMs, cpuIterations int) *Worker {
	buf := make([]byte, memoryMiB*1024*1024)
	// Touch every page so the OS actually commits the physical memory.
	for i := range buf {
		buf[i] = 1
	}
	return &Worker{buf: buf, SleepMs: sleepMs, CPUIterations: cpuIterations}
}

// Crunch performs CPU-intensive work by repeatedly hashing chunks of the
// buffer. Each iteration hashes a 4 KiB window, sliding through the buffer
// CPUIterations times.
func (w *Worker) Crunch() {
	const chunkSize = 4096
	for i := 0; i < w.CPUIterations; i++ {
		offset := (i * chunkSize) % len(w.buf)
		end := offset + chunkSize
		if end > len(w.buf) {
			end = len(w.buf)
		}
		sha256.Sum256(w.buf[offset:end])
	}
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
