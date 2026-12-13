// Go on MINIX smoke test: runtime start-up, goroutines and channels,
// timers, the environment, files, a child process, a panic recovered.
package main

import (
	"bufio"
	"fmt"
	"io"
	"net"
	"net/http"
	"os"
	"os/exec"
	"os/signal"
	"runtime"
	"strings"
	"sync"
	"syscall"
	"time"
)

func main() {
	fmt.Printf("hello from Go %s on %s/%s, %d CPUs\n", runtime.Version(), runtime.GOOS, runtime.GOARCH, runtime.NumCPU())

	var wg sync.WaitGroup
	results := make(chan int, 100)
	for i := 0; i < 100; i++ {
		wg.Add(1)
		go func(n int) {
			defer wg.Done()
			s := 0
			for j := 0; j <= n*1000; j++ {
				s += j
			}
			results <- s % 7
		}(i)
	}
	wg.Wait()
	close(results)
	sum := 0
	for r := range results {
		sum += r
	}
	fmt.Println("goroutines: sum", sum)

	start := time.Now()
	time.Sleep(200 * time.Millisecond)
	fmt.Println("sleep ok:", time.Since(start) >= 200*time.Millisecond)

	t := time.NewTimer(50 * time.Millisecond)
	select {
	case <-t.C:
		fmt.Println("timer ok")
	case <-time.After(5 * time.Second):
		fmt.Println("timer FAILED")
	}

	f, err := os.CreateTemp("", "gotest")
	if err != nil {
		fmt.Println("tempfile:", err)
		os.Exit(1)
	}
	f.WriteString("data")
	f.Close()
	b, err := os.ReadFile(f.Name())
	fmt.Println("file:", string(b), err)
	os.Remove(f.Name())

	ents, err := os.ReadDir("/etc")
	fmt.Println("readdir /etc:", len(ents) > 5, err)

	out, err := exec.Command("/bin/echo", "child", "ok").Output()
	fmt.Printf("exec: %q %v\n", out, err)

	func() {
		defer func() { fmt.Println("recovered:", recover() != nil) }()
		var p *int
		*p = 1
	}()

	// TCP over loopback: a server goroutine echoes a line.
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		fmt.Println("listen:", err)
	} else {
		go func() {
			c, err := ln.Accept()
			if err != nil {
				return
			}
			line, _ := bufio.NewReader(c).ReadString('\n')
			c.Write([]byte("echo " + line))
			c.Close()
		}()
		c, err := net.DialTimeout("tcp", ln.Addr().String(), 5*time.Second)
		if err != nil {
			fmt.Println("dial:", err)
		} else {
			c.Write([]byte("ping\n"))
			c.SetReadDeadline(time.Now().Add(5 * time.Second))
			b, err := io.ReadAll(c)
			fmt.Printf("tcp: %q %v\n", b, err)
			c.Close()
		}
		ln.Close()
	}

	// HTTP over loopback.
	hl, err := net.Listen("tcp", "127.0.0.1:0")
	if err == nil {
		srv := &http.Server{Handler: http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			fmt.Fprintf(w, "hi %s", r.URL.Path)
		})}
		go srv.Serve(hl)
		resp, err := http.Get("http://" + hl.Addr().String() + "/go")
		if err != nil {
			fmt.Println("http:", err)
		} else {
			b, _ := io.ReadAll(resp.Body)
			resp.Body.Close()
			fmt.Printf("http: %q\n", b)
		}
		srv.Close()
	}

	// Signals: os/signal delivery of a signal sent to ourselves.
	sigs := make(chan os.Signal, 1)
	signal.Notify(sigs, syscall.SIGUSR1)
	syscall.Kill(os.Getpid(), syscall.SIGUSR1)
	select {
	case s := <-sigs:
		fmt.Println("signal:", s)
	case <-time.After(5 * time.Second):
		fmt.Println("signal: TIMEOUT")
	}

	// Asynchronous preemption: a tight loop must not starve a timer.
	stop := make(chan bool)
	go func() {
		for {
			select {
			case <-stop:
				return
			default:
			}
			x := 0
			for i := 0; i < 1e9; i++ {
				x += i
			}
			_ = x
		}
	}()
	t0 := time.Now()
	time.Sleep(100 * time.Millisecond)
	fmt.Println("preempt ok:", time.Since(t0) < 3*time.Second)
	close(stop)

	// GC: allocate and drop a few hundred MB.
	var keep [][]byte
	for i := 0; i < 300; i++ {
		keep = append(keep, make([]byte, 1<<20))
		if len(keep) > 32 {
			keep = keep[1:]
		}
	}
	runtime.GC()
	var ms runtime.MemStats
	runtime.ReadMemStats(&ms)
	fmt.Println("gc: cycles", ms.NumGC > 0, "heap MB", ms.HeapAlloc>>20)

	// Pipes to a child.
	cmd := exec.Command("/usr/bin/tr", "a-z", "A-Z")
	cmd.Stdin = strings.NewReader("pipe")
	up, err := cmd.Output()
	fmt.Printf("pipe: %q %v\n", up, err)

	exe, _ := os.Executable()
	host, _ := os.Hostname()
	fmt.Println("executable:", exe, "hostname:", host != "")
	fmt.Println("GO-HELLO-OK")
}
