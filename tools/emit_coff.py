import ctypes as C,sys,os
L=C.CDLL('/usr/lib/x86_64-linux-gnu/libLLVM-19.so')
P=C.c_void_p; S=C.c_char_p; I=C.c_int
def f(name,res,*args):
    fn=getattr(L,name);fn.restype=res;fn.argtypes=args;return fn
for x in ['TargetInfo','Target','TargetMC','AsmParser','AsmPrinter']:
    f('LLVMInitializeX86'+x,None)()
module=f('LLVMModuleCreateWithName',P,S)(b'native_telemetry')
triple=b'x86_64-pc-windows-msvc'
f('LLVMSetTarget',None,P,S)(module,triple)
asm=open(sys.argv[1],'rb').read()
f('LLVMSetModuleInlineAsm2',None,P,S,C.c_size_t)(module,asm,len(asm))
target=P(); err=S()
rc=f('LLVMGetTargetFromTriple',I,S,C.POINTER(P),C.POINTER(S))(triple,C.byref(target),C.byref(err))
if rc: raise RuntimeError(err.value)
tm=f('LLVMCreateTargetMachine',P,P,S,S,S,I,I,I)(target,triple,b'generic',b'',2,0,0)
rc=f('LLVMTargetMachineEmitToFile',I,P,P,S,I,C.POINTER(S))(tm,module,os.fsencode(sys.argv[2]),1,C.byref(err))
if rc: raise RuntimeError(err.value)
