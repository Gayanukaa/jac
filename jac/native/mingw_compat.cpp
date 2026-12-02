// Slice objects dllimport _setjmp, which ucrtbase lacks; mingw maps it here.
extern "C" int __intrinsic_setjmpex(void *buf, void *frame);
extern "C" void *__imp__setjmp = (void *)&__intrinsic_setjmpex;
