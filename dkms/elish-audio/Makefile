# Out-of-tree build of the two elish audio overrides against the Arch headers:
#   snd-soc-sm8250  - machine driver with the fork's TDM support + stock amp map
#   q6asm-dai       - playback restricted to S16 (S24 path loses ~36 dB here)
obj-m := snd-soc-sm8250.o q6asm-dai.o
snd-soc-sm8250-y := sm8250.o

ccflags-y += -I$(src) -I$(src)/qdsp6
