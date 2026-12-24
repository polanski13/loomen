import ctypes, sys

system = ctypes.CDLL('/usr/lib/libSystem.dylib', use_errno=True)
for pid in map(int, sys.argv[1:]):
    known = (ctypes.c_uint64 * 40)()
    if system.proc_pid_rusage(pid, 4, ctypes.byref(known)) != 0:
        print(0, 0)
        continue
    fields = list(known)[2:]
    print(fields[29], fields[7])
