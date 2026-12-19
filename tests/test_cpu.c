/* Test-only Linux harness. Not part of the executable or runtime.
   Windows x64 ABI simulated by GCC ms_abi. OS calls replaced by a stub. */
#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#define MS __attribute__((ms_abi))
extern MS int cpu_percent(const uint64_t *old, const uint64_t *now);
extern MS void cpu_identify(void);
extern MS void cpu_sample(void);
extern const char *cpuName;
extern int32_t metrics[12];
static uint64_t next[3];
static int ok = 1;
MS int GetSystemTimes(uint64_t *idle,uint64_t *kernel,uint64_t *user) {
    if (!ok) return 0;
    *idle=next[0];*kernel=next[1];*user=next[2];return 1;
}
static void sample(uint64_t i,uint64_t k,uint64_t u,int expect) {
    next[0]=i;next[1]=k;next[2]=u;
    cpu_sample();assert(metrics[2]==expect);
}
int main(void) {
    uint64_t z[]={0,0,0}, half[]={50,80,20}, idle[]={100,100,0},
      busy[]={0,50,50}, bad[]={51,50,50}, huge[]={0,UINT64_MAX,0},
      overflow[]={0,UINT64_MAX,1};
    assert(cpu_percent(z,half)==50);
    assert(cpu_percent(z,idle)==0);
    assert(cpu_percent(z,busy)==100);
    assert(cpu_percent(z,z)==-1);
    assert(cpu_percent(half,z)==-1);
    assert(cpu_percent(z,bad)==-1);
    assert(cpu_percent(z,huge)==100);
    assert(cpu_percent(z,overflow)==-1);
    cpu_identify(); assert(cpuName && strlen(cpuName)>0 && strlen(cpuName)<=48);
    printf("CPUID returned: %s\n",cpuName);
    sample(100,200,100,-1);
    sample(150,280,120,50);
    sample(250,380,120,0);
    sample(250,450,150,100);
    ok=0; sample(250,450,150,-1);
    ok=1; sample(280,480,150,-1);
    sample(330,560,170,50);
    for(int i=0;i<12;i++) if(i!=2) assert(metrics[i]==-1);
    puts("PASS: CPU percent, CPUID, first sample, zero/full usage, invalid counters, API failure/recovery, unavailable metrics.");
}
