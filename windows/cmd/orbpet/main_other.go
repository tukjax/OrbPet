//go:build !windows

package main

import (
	"fmt"
	"os"

	"orbpet/core"
)

func main() {
	for _, arg := range os.Args[1:] {
		switch arg {
		case "--version", "-v":
			fmt.Printf("OrbPet %s (cross-platform core)\n", core.Version)
			return
		case "--selftest":
			os.Exit(runSelftest())
		}
	}
	fmt.Println("OrbPet Go client targets Windows GUI (Win32). Run with --selftest to verify core on macOS/Linux, or build OrbPet.app via ./build.sh on macOS.")
}
