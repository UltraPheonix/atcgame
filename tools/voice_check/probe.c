/* Speaks lines with phonon.h alone, without anything the helper does afterwards.   probe DIR OUT < "name TAB voice name TAB seed TAB text"
 * gcc -O2 -Ivendor/voices/include -Itools/voice_host tools/voice_check/probe.c -o probe -Lvendor/voices/linux -lonnxruntime -lm -lpthread    (LD_LIBRARY_PATH=vendor/voices/linux)
 * TOK=1 prints the word pieces instead. */
#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>
#include <stdint.h>
#include <time.h>
#include <unistd.h>
#include <malloc.h>
static int rate=24000; static void*need(void*p){if(!p)abort();return p;}
static double now_ms(void){struct timespec t;clock_gettime(CLOCK_MONOTONIC,&t);return t.tv_sec*1e3+t.tv_nsec/1e6;}
static double cpu(void){struct timespec t;clock_gettime(CLOCK_PROCESS_CPUTIME_ID,&t);return t.tv_sec*1e3+t.tv_nsec/1e6;}
static long mb(void){long a,b;FILE*f=fopen("/proc/self/statm","r");if(fscanf(f,"%ld %ld",&a,&b)!=2)b=0;fclose(f);return b*4096>>20;}
#include "phonon.h"
int main(int c,char**v){ (void)c; if(!ph_load(v[1],2)) return 1; fprintf(stderr,"%ld MB\n",mb()); static char l[8192]; while(fgets(l,sizeof l,stdin)){ l[strcspn(l,"\n")]=0; char*n=strtok(l,"\t"),*w=strtok(NULL,"\t"),*s=strtok(NULL,"\t"),*t=strtok(NULL,"\t"); if(!t) continue; int vi=-1; for(int i=0;i<ph.voices;i++) if(!strcmp(ph.name[i],w)) vi=i; if(vi<0){fprintf(stderr,"no voice %s\n",w);continue;}
 if(getenv("TOK")){int o[512],m=cut_text(t,o,512); printf("["); for(int i=0;i<m;i++) printf("%s%d",i?", ":"",o[i]); printf("]\n"); continue;} size_t k; int e; double a=now_ms(),b=cpu(); float*x=ph_speak(vi,t,strtoull(s,0,10),&k,&e); double d=now_ms()-a,g=cpu()-b; if(!x){printf("%s FAILED\n",n);continue;} char p[4096]; snprintf(p,sizeof p,"%s/%s.wav",v[2],n); FILE*f=fopen(p,"wb"); uint32_t q=(uint32_t)k*2,r=q+36,h1=16,h2=1|1<<16,h3=24000,h4=48000,h5=2|16<<16; fwrite("RIFF",1,4,f);fwrite(&r,4,1,f);fwrite("WAVEfmt ",1,8,f);fwrite(&h1,4,1,f);fwrite(&h2,4,1,f);fwrite(&h3,4,1,f);fwrite(&h4,4,1,f);fwrite(&h5,4,1,f);fwrite("data",1,4,f);fwrite(&q,4,1,f); for(size_t i=0;i<k;i++){float u=x[i]>1?1:x[i]<-1?-1:x[i]; int16_t y=(int16_t)lrintf(u*32767);fwrite(&y,2,1,f);} fclose(f); free(x);
 printf("%s\t%.2f s\t%s\t%.0f ms\tcpu %.0f ms\t%ld MB\n",n,k/24000.,e?"ended":"NO END",d,g,mb()); fflush(stdout);} return 0; }
