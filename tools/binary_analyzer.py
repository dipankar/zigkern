#!/usr/bin/env python3
"""
ZigKern Binary Analyzer and Unikernel Generator
Analyzes target binaries for syscall requirements and generates unikernel images
"""

import sys
import subprocess
import os
import json
import struct
import argparse
from pathlib import Path
from typing import Dict, List, Set, Optional, Tuple

class BinaryAnalyzer:
    """Analyze ELF binaries for unikernel compatibility"""

    def __init__(self, binary_path: str):
        self.binary_path = Path(binary_path)
        self.analysis = {}

    def check_prerequisites(self):
        """Check if required tools are available"""
        tools = ['file', 'readelf', 'objdump', 'strace', 'ldd']
        missing = []

        for tool in tools:
            if subprocess.run(['which', tool], capture_output=True).returncode != 0:
                missing.append(tool)

        if missing:
            print(f"❌ Missing required tools: {', '.join(missing)}")
            print("Install with: sudo apt install binutils strace file")
            return False

        return True

    def analyze_file_type(self) -> Dict:
        """Basic file type analysis"""
        result = subprocess.run(['file', str(self.binary_path)],
                              capture_output=True, text=True)

        file_info = result.stdout.strip()

        analysis = {
            'raw_output': file_info,
            'is_elf': 'ELF' in file_info,
            'is_32bit': '32-bit' in file_info,
            'is_64bit': '64-bit' in file_info,
            'is_executable': 'executable' in file_info,
            'is_static': 'statically linked' in file_info,
            'is_dynamic': 'dynamically linked' in file_info,
            'architecture': None
        }

        if 'Intel 80386' in file_info or 'i386' in file_info:
            analysis['architecture'] = 'x86'
        elif 'x86-64' in file_info or 'x86_64' in file_info:
            analysis['architecture'] = 'x86_64'
        elif 'ARM' in file_info:
            analysis['architecture'] = 'arm'

        return analysis

    def analyze_dependencies(self) -> Dict:
        """Analyze library dependencies"""
        deps = {
            'has_dependencies': False,
            'libraries': [],
            'is_statically_linked': False
        }

        # Check with ldd
        result = subprocess.run(['ldd', str(self.binary_path)],
                              capture_output=True, text=True)

        if 'not a dynamic executable' in result.stdout or 'not a dynamic executable' in result.stderr:
            deps['is_statically_linked'] = True
        elif result.returncode == 0:
            deps['has_dependencies'] = True
            deps['libraries'] = [line.strip() for line in result.stdout.split('\n')
                               if line.strip() and '=>' in line]

        return deps

    def analyze_syscalls_static(self) -> Dict:
        """Static analysis of syscall usage using objdump"""
        syscalls = {
            'direct_syscalls': [],
            'libc_calls': [],
            'socket_functions': [],
            'file_functions': [],
            'memory_functions': [],
            'process_functions': []
        }

        # Use objdump to find symbol references
        result = subprocess.run(['objdump', '-T', str(self.binary_path)],
                              capture_output=True, text=True)

        if result.returncode != 0:
            # Try with -t for static binaries
            result = subprocess.run(['objdump', '-t', str(self.binary_path)],
                                  capture_output=True, text=True)

        symbols = result.stdout.lower()

        # Common libc functions that indicate syscall usage
        socket_funcs = ['socket', 'bind', 'listen', 'accept', 'connect', 'send', 'recv', 'setsockopt']
        file_funcs = ['open', 'read', 'write', 'close', 'lseek', 'stat', 'fstat', 'access']
        memory_funcs = ['malloc', 'free', 'mmap', 'munmap', 'brk', 'sbrk']
        process_funcs = ['fork', 'exec', 'wait', 'exit', 'getpid', 'kill']

        for func in socket_funcs:
            if func in symbols:
                syscalls['socket_functions'].append(func)

        for func in file_funcs:
            if func in symbols:
                syscalls['file_functions'].append(func)

        for func in memory_funcs:
            if func in symbols:
                syscalls['memory_functions'].append(func)

        for func in process_funcs:
            if func in symbols:
                syscalls['process_functions'].append(func)

        return syscalls

    def analyze_syscalls_dynamic(self) -> Dict:
        """Dynamic analysis using strace"""
        syscalls = {
            'used_syscalls': set(),
            'syscall_counts': {},
            'network_activity': False,
            'file_activity': False,
            'memory_activity': False
        }

        try:
            # Run binary with strace for a short time
            result = subprocess.run([
                'timeout', '5',
                'strace', '-c', '-e', 'trace=all',
                str(self.binary_path), '--help'
            ], capture_output=True, text=True, timeout=10)

            # Parse strace -c summary table. Example row:
            #   33.05    0.000158           8        19           mmap
            # Columns: %time seconds usecs/call calls [errors] syscall
            for line in result.stderr.split('\n'):
                parts = line.split()
                if not parts:
                    continue

                # Skip separator/header/total lines.
                if parts[0].startswith('-') or parts[0].startswith('%'):
                    continue
                if 'syscall' in line or 'total' in line:
                    continue

                # A data row ends with the syscall name and has at least 4 numeric columns.
                if len(parts) >= 5:
                    syscall_name = parts[-1]
                    if all(p.replace('.', '').replace('-', '').isdigit() for p in parts[-5:-1]):
                        syscalls['used_syscalls'].add(syscall_name)

                        # Categorize syscalls
                        if syscall_name in ['socket', 'bind', 'listen', 'accept', 'connect', 'sendto', 'recvfrom']:
                            syscalls['network_activity'] = True
                        elif syscall_name in ['open', 'openat', 'read', 'write', 'close', 'fstat', 'stat', 'lseek', 'access']:
                            syscalls['file_activity'] = True
                        elif syscall_name in ['mmap', 'munmap', 'brk', 'mprotect']:
                            syscalls['memory_activity'] = True

        except (subprocess.TimeoutExpired, subprocess.CalledProcessError):
            pass  # Some binaries might not run without arguments

        syscalls['used_syscalls'] = list(syscalls['used_syscalls'])
        return syscalls

    def analyze_elf_structure(self) -> Dict:
        """Detailed ELF structure analysis"""
        elf_info = {
            'entry_point': None,
            'program_headers': [],
            'section_headers': [],
            'loadable_segments': []
        }

        # Get ELF header info
        result = subprocess.run(['readelf', '-h', str(self.binary_path)],
                              capture_output=True, text=True)

        for line in result.stdout.split('\n'):
            if 'Entry point address:' in line:
                elf_info['entry_point'] = line.split(':')[1].strip()

        # Get program headers
        result = subprocess.run(['readelf', '-l', str(self.binary_path)],
                              capture_output=True, text=True)

        # Use readelf -Wl for wider, machine-parseable output.
        result = subprocess.run(['readelf', '-Wl', str(self.binary_path)],
                                capture_output=True, text=True)

        in_headers = False
        current_segment = None
        for line in result.stdout.split('\n'):
            if 'Program Headers:' in line:
                in_headers = True
                continue
            if not in_headers:
                continue
            if not line.strip():
                continue
            stripped = line.lstrip()
            # A segment header line starts with an uppercase type token.
            known_types = {'PHDR', 'INTERP', 'LOAD', 'DYNAMIC', 'NOTE', 'GNU_PROPERTY', 'GNU_EH_FRAME', 'GNU_STACK', 'GNU_RELRO'}
            first_token = stripped.split()[0] if stripped else ''
            if first_token in known_types:
                parts = line.split()
                if len(parts) >= 5:
                    current_segment = {
                        'type': parts[0].strip(),
                        'offset': parts[1],
                        'vaddr': parts[2],
                        'paddr': parts[3],
                        'filesz': parts[4],
                        'memsz': parts[5] if len(parts) > 5 else 'N/A',
                        'flags': parts[6] if len(parts) > 6 else 'N/A',
                        'align': parts[7] if len(parts) > 7 else 'N/A',
                    }
                    elf_info['program_headers'].append(current_segment)

                    if current_segment['type'] == 'LOAD':
                        elf_info['loadable_segments'].append(current_segment)

        return elf_info

    def generate_compatibility_report(self) -> Dict:
        """Generate ZigKern compatibility assessment"""

        file_analysis = self.analyze_file_type()
        deps = self.analyze_dependencies()
        static_syscalls = self.analyze_syscalls_static()
        dynamic_syscalls = self.analyze_syscalls_dynamic()
        elf_info = self.analyze_elf_structure()

        # ZigKern supported syscalls
        supported_syscalls = {
            'write', 'read', 'exit', 'allocate', 'free', 'open', 'close',
            'getpid', 'sleep', 'get_time'
        }

        # Assess compatibility
        compatibility = {
            'overall_score': 0,
            'compatible': False,
            'issues': [],
            'requirements': [],
            'recommendations': []
        }

        score = 100

        # Check architecture
        if file_analysis.get('architecture') not in ['x86', 'x86_64']:
            compatibility['issues'].append("Unsupported architecture")
            score -= 50
        else:
            compatibility['requirements'].append(f"Architecture: {file_analysis['architecture']}")

        # Check if it's an executable
        if not file_analysis.get('is_executable'):
            compatibility['issues'].append("Not an executable file")
            score -= 30

        # Static linking preferred
        if not deps.get('is_statically_linked'):
            compatibility['issues'].append("Not statically linked - requires library support")
            compatibility['recommendations'].append("Recompile with static linking: -static flag")
            score -= 20
        else:
            compatibility['requirements'].append("Static linking: ✓")

        # Check syscall compatibility
        used_syscalls = set(dynamic_syscalls.get('used_syscalls', []))
        unsupported = used_syscalls - supported_syscalls

        if unsupported:
            compatibility['issues'].append(f"Uses unsupported syscalls: {', '.join(unsupported)}")
            compatibility['recommendations'].append("Implement missing syscalls in ZigKern")
            score -= len(unsupported) * 5

        # Network requirements
        if dynamic_syscalls.get('network_activity') or static_syscalls.get('socket_functions'):
            compatibility['requirements'].append("Network stack: Required")
            compatibility['recommendations'].append("Use kernel-universal or a networking-enabled kernel")
        else:
            compatibility['requirements'].append("Network stack: Not required")

        compatibility['overall_score'] = max(0, score)
        compatibility['compatible'] = score >= 70

        return {
            'file_analysis': file_analysis,
            'dependencies': deps,
            'static_syscalls': static_syscalls,
            'dynamic_syscalls': dynamic_syscalls,
            'elf_structure': elf_info,
            'compatibility': compatibility
        }

    def print_report(self, report: Dict):
        """Print a comprehensive report"""
        print("=" * 60)
        print(f"🔍 ZigKern Binary Analysis Report")
        print(f"📁 Binary: {self.binary_path}")
        print("=" * 60)

        # File info
        file_info = report['file_analysis']
        print(f"\n📋 File Information:")
        print(f"   Type: {file_info['raw_output']}")
        print(f"   Architecture: {file_info.get('architecture', 'Unknown')}")
        print(f"   Statically linked: {report['dependencies']['is_statically_linked']}")

        # ELF structure
        elf = report['elf_structure']
        print(f"\n🗂️  ELF Structure:")
        print(f"   Entry point: {elf.get('entry_point', 'Unknown')}")
        print(f"   Loadable segments: {len(elf.get('loadable_segments', []))}")

        # Syscalls
        dynamic = report['dynamic_syscalls']
        print(f"\n⚙️  Syscall Analysis:")
        print(f"   Used syscalls: {len(dynamic.get('used_syscalls', []))}")
        if dynamic.get('used_syscalls'):
            print(f"   Syscalls: {', '.join(dynamic['used_syscalls'][:10])}")
        print(f"   Network activity: {dynamic.get('network_activity', False)}")
        print(f"   File I/O: {dynamic.get('file_activity', False)}")

        # Compatibility
        compat = report['compatibility']
        print(f"\n🎯 ZigKern Compatibility:")
        print(f"   Score: {compat['overall_score']}/100")
        print(f"   Compatible: {'✅ YES' if compat['compatible'] else '❌ NO'}")

        if compat['issues']:
            print(f"\n❌ Issues:")
            for issue in compat['issues']:
                print(f"   • {issue}")

        if compat['requirements']:
            print(f"\n📋 Requirements:")
            for req in compat['requirements']:
                print(f"   • {req}")

        if compat['recommendations']:
            print(f"\n💡 Recommendations:")
            for rec in compat['recommendations']:
                print(f"   • {rec}")

class UnikerneGenerator:
    """Generate ZigKern unikernel images with embedded binaries"""

    def __init__(self, binary_path: str):
        self.binary_path = Path(binary_path)
        self.zigkern_root = Path(__file__).parent.parent

    def generate_unikernel(self, output_name: str, analysis_report: Dict) -> str:
        """Generate a custom unikernel with the binary embedded"""

        print(f"\n🔨 Generating ZigKern unikernel: {output_name}")

        # Choose kernel template based on requirements
        compat = analysis_report['compatibility']
        if any('network' in req.lower() for req in compat.get('requirements', [])):
            kernel_template = 'advanced_kernel_64_multiboot.zig'
            print("   Using advanced kernel template (networking support)")
        else:
            kernel_template = 'redis_unikernel_working.zig'
            print("   Using working Redis template")

        # Generate embedded binary
        binary_zig = self.zigkern_root / 'src' / f'{output_name}_binary.zig'
        self._embed_binary(binary_zig)

        # Generate custom kernel
        kernel_zig = self.zigkern_root / 'src' / f'{output_name}_kernel.zig'
        self._generate_kernel(kernel_zig, kernel_template, binary_zig, analysis_report, output_name)

        # Build the kernel
        kernel_path = self._build_kernel(kernel_zig, output_name)

        print(f"✅ Unikernel generated: {kernel_path}")
        return str(kernel_path)

    def _embed_binary(self, output_path: Path):
        """Embed binary as Zig array"""
        print(f"   📦 Embedding binary: {self.binary_path.name}")

        with open(self.binary_path, 'rb') as f:
            binary_data = f.read()

        with open(output_path, 'w') as f:
            f.write("// Embedded application binary\n")
            f.write("// Generated automatically\n\n")
            f.write(f"pub const APP_BINARY_SIZE: usize = {len(binary_data)};\n\n")
            f.write("pub const APP_BINARY_DATA: [APP_BINARY_SIZE]u8 = .{\n")

            chunk_size = 16
            for i in range(0, len(binary_data), chunk_size):
                chunk = binary_data[i:i+chunk_size]
                hex_values = ', '.join(f'0x{b:02x}' for b in chunk)
                f.write(f"    {hex_values},\n")

            f.write("};\n")

    def _generate_kernel(self, kernel_path: Path, template: str, binary_path: Path, analysis: Dict, output_name: str):
        """Generate custom kernel with embedded application"""
        print(f"   🔧 Generating kernel from template: {template}")

        template_path = self.zigkern_root / 'src' / template

        # Read template
        with open(template_path, 'r') as f:
            kernel_code = f.read()

        # Add binary import - ensure filename matches what we generated
        binary_filename = f'{output_name}_binary.zig'
        binary_import = f'const app_binary = @import("{binary_filename}");\n'

        # Insert after existing imports
        import_pos = kernel_code.find('const std = @import("std");')
        if import_pos != -1:
            end_pos = kernel_code.find('\n', import_pos) + 1
            kernel_code = kernel_code[:end_pos] + binary_import + kernel_code[end_pos:]

        # Customize for the specific application
        app_name = self.binary_path.stem.replace('-', '_')  # Make valid identifier
        kernel_code = kernel_code.replace(
            'Redis',
            app_name.capitalize()
        ).replace(
            'redis',
            app_name.lower()
        )

        # Add application loading code
        app_loader = f'''
// Load embedded {app_name} application
fn load_embedded_application() void {{
    print_string("=== LOADING {app_name.upper()} APPLICATION ===\\n");
    print_string("Binary size: ");
    print_number(app_binary.APP_BINARY_SIZE);
    print_string(" bytes\\n");

    // Allocate memory for application
    const app_memory = simple_alloc(app_binary.APP_BINARY_SIZE) orelse {{
        print_string("✗ Failed to allocate memory for {app_name}\\n");
        return;
    }};

    // Copy application binary to allocated memory
    const app_data = @as([*]u8, @ptrCast(app_memory));
    @memcpy(app_data[0..app_binary.APP_BINARY_SIZE], &app_binary.APP_BINARY_DATA);

    print_string("✓ {app_name.capitalize()} application loaded at 0x");
    print_hex(@intFromPtr(app_memory));
    print_string("\\n");

    // TODO: Parse ELF and execute
    print_string("✓ Ready to execute {app_name}\\n");
}}
'''

        # Insert app loader before _start function
        start_pos = kernel_code.find('export fn _start()')
        if start_pos != -1:
            kernel_code = kernel_code[:start_pos] + app_loader + '\n' + kernel_code[start_pos:]

        # Add call to load application
        simulate_pos = kernel_code.find('simulate_redis();')
        if simulate_pos != -1:
            kernel_code = kernel_code.replace(
                'simulate_redis();',
                f'load_embedded_application();'
            )

        with open(kernel_path, 'w') as f:
            f.write(kernel_code)

    def _build_kernel(self, kernel_path: Path, output_name: str) -> Path:
        """Build the custom kernel"""
        print(f"   🔨 Building kernel...")

        output_path = self.zigkern_root / 'build' / 'kernels' / f'{output_name}_unikernel'

        cmd = [
            'zig', 'build-exe', str(kernel_path),
            '-target', 'x86-freestanding',
            '--script', str(self.zigkern_root / 'build' / 'boot_test.ld'),
            '--name', f'{output_name}_unikernel'
        ]

        result = subprocess.run(cmd, cwd=self.zigkern_root, capture_output=True, text=True)

        if result.returncode != 0:
            print(f"❌ Build failed: {result.stderr}")
            raise RuntimeError("Kernel build failed")

        # Move to correct location
        subprocess.run(['mv', f'{output_name}_unikernel', str(output_path)], cwd=self.zigkern_root)

        return output_path

def main():
    parser = argparse.ArgumentParser(description='ZigKern Binary Analyzer and Unikernel Generator')
    parser.add_argument('binary', help='Path to binary to analyze')
    parser.add_argument('-g', '--generate', help='Generate unikernel with this name')
    parser.add_argument('-o', '--output', help='Output file for analysis (JSON)')
    parser.add_argument('--json', action='store_true', help='Output analysis as JSON')

    args = parser.parse_args()

    if not os.path.exists(args.binary):
        print(f"❌ Binary not found: {args.binary}")
        sys.exit(1)

    # Analyze binary
    analyzer = BinaryAnalyzer(args.binary)

    if not analyzer.check_prerequisites():
        sys.exit(1)

    print(f"🔍 Analyzing binary: {args.binary}")
    report = analyzer.generate_compatibility_report()

    if args.json:
        print(json.dumps(report, indent=2, default=str))
    else:
        analyzer.print_report(report)

    # Save analysis
    if args.output:
        with open(args.output, 'w') as f:
            json.dump(report, f, indent=2, default=str)
        print(f"\n💾 Analysis saved to: {args.output}")

    # Generate unikernel
    if args.generate:
        generator = UnikerneGenerator(args.binary)
        try:
            kernel_path = generator.generate_unikernel(args.generate, report)
            print(f"\n🎉 Unikernel ready: {kernel_path}")
            print(f"   Test with: ./tools/kernel_dev_harness.sh bochs")
        except Exception as e:
            print(f"❌ Unikernel generation failed: {e}")
            sys.exit(1)

if __name__ == '__main__':
    main()