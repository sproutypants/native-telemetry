#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#define MS __attribute__((ms_abi))
extern int MS gpu_open(void),gpu_poll(void);
extern void MS gpu_close(void),gpu_publish(void),gpu_copy_sample(void);
extern void MS gpu_start(void),gpu_stop(void);
extern const char * MS format_metric(unsigned);
extern int32_t metrics[22],gpuStatus,gpuSequence;
extern uint64_t gpuStamp,gpuEvent;
extern char gpuModelText[],gpuModelLabel[];
static uint64_t now=5000,total=16ULL<<30,used=4ULL<<30;
static unsigned temp=42,power=61234,busy=27;
static int loads,unloads,inits,shutdowns,qcalls,handles,closed,signaled;
static int missing,missing_required,no_dll,init_error,handle_error,query_error,loss,thread_err;
static unsigned flags_seen;
static unsigned graphics=2805,memclock=14001,fan=0;
static int missing_extra,extra_error,extra_loss;
static int MS nvClock(uint64_t h,unsigned type,unsigned *v){assert(h==99&&(type==0||type==2));*v=type==0?graphics:memclock;return extra_loss?15:extra_error;}
static int MS nvFan(uint64_t h,unsigned *v){assert(h==99);*v=fan;return extra_loss?15:extra_error;}
static unsigned name_calls;
static int missing_name,name_mode;
static int MS nvModel(uint64_t h,char *name,unsigned n){assert(h==99&&n==96);name_calls++;if(name_mode==1){strcpy(name,"fake");return 3;}if(name_mode==2){memset(name,'X',n);return 0;}if(name_mode==3){strcpy(name,"bad\nname");return 0;}if(name_mode==4){name[0]=0;return 0;}if(name_mode==5){memset(name,'X',n-1);name[n-1]=0;return 0;}strcpy(name,"NVIDIA GeForce RTX 5080");return 0;}
static int MS nvInit(void){inits++;return init_error;}
static int MS nvShutdown(void){shutdowns++;return 0;}
static int MS nvHandle(unsigned idx,uint64_t *h){assert(idx==0);if(handle_error)return 4;*h=99;handles++;return 0;}
static int MS nvTemp(uint64_t h,unsigned sensor,unsigned *t){assert(h==99&&sensor==0);qcalls++;*t=temp;return loss?15:query_error;}
static int MS nvPower(uint64_t h,unsigned *p){assert(h==99);qcalls++;*p=power;return query_error;}
static int MS nvUtil(uint64_t h,unsigned *u){assert(h==99);qcalls++;u[0]=busy;u[1]=93;return query_error;}
static int MS nvMemory(uint64_t h,uint64_t *m){assert(h==99);qcalls++;m[0]=total;m[1]=total-used;m[2]=used;return query_error;}
uint64_t MS LoadLibraryExW(const uint16_t *s,uint64_t file,unsigned flags){assert(s[0]=='n'&&s[7]=='l'&&s[8]==0&&!file);flags_seen=flags;assert(flags==0x800);if(no_dll)return 0;loads++;return 5;}
void * MS GetProcAddress(uint64_t h,const char *s){assert(h==5);if(!strcmp(s,"nvmlInit_v2"))return missing_required?NULL:nvInit;if(!strcmp(s,"nvmlShutdown"))return nvShutdown;if(!strcmp(s,"nvmlDeviceGetHandleByIndex_v2"))return nvHandle;if(!strcmp(s,"nvmlDeviceGetTemperature"))return nvTemp;if(!strcmp(s,"nvmlDeviceGetPowerUsage"))return missing?NULL:nvPower;if(!strcmp(s,"nvmlDeviceGetUtilizationRates"))return nvUtil;if(!strcmp(s,"nvmlDeviceGetMemoryInfo"))return nvMemory;if(!strcmp(s,"nvmlDeviceGetName"))return missing_name?NULL:nvModel;if(!strcmp(s,"nvmlDeviceGetClockInfo"))return missing_extra?NULL:nvClock;if(!strcmp(s,"nvmlDeviceGetFanSpeed"))return missing_extra?NULL:nvFan;assert(!"unexpected export");return NULL;}
int MS FreeLibrary(uint64_t h){assert(h==5);unloads++;return 1;}
uint64_t MS GetTickCount64(void){return now;}
uint64_t MS CreateEventW(void *a,int manual,int initial,void *name){assert(!a&&manual==1&&!initial&&!name);return 8;}
uint64_t MS CreateThread(void *sec,uint64_t size,void *start,void *arg,unsigned flags,void *id){assert(!sec&&!size&&start&&!arg&&!flags&&!id);return thread_err?0:9;}
int MS CloseHandle(uint64_t h){assert(h==8||h==9);closed++;return 1;}
int MS SetEvent(uint64_t h){assert(h==8);signaled++;return 1;}
unsigned MS WaitForSingleObject(uint64_t h,unsigned ms){assert(h==8||h==9);assert(ms==0||ms==1000||ms==5000||ms==10000);return h==9?0:258;}
static void sample(int t,int p,int b,int v){gpu_publish();gpu_copy_sample();assert(metrics[3]==t&&metrics[4]==p&&metrics[5]==b&&metrics[6]==v);}
int main(void){
 assert(gpu_open()&&flags_seen==0x800&&loads==1&&inits==1&&handles==1);
 for(int i=0;i<1000;i++){assert(gpu_poll()==4);sample(4200,6123,27,25);}
 assert(!strcmp(format_metric(3),"42 \260C"));
 assert(!strcmp(format_metric(4),"61.23 W"));
 assert(qcalls==4000&&name_calls==1);
 assert(!strcmp(gpuModelText,"NVIDIA GeForce RTX 5080")&&!strcmp(gpuModelLabel,"GPU / NVIDIA GeForce RTX 5080"));
 assert(metrics[19]==2805&&metrics[20]==14001&&metrics[21]==0);
 assert(!strcmp(format_metric(19),"2805 MHz")&&!strcmp(format_metric(20),"14001 MHz")&&!strcmp(format_metric(21),"0 %"));
 graphics=UINT32_MAX;memclock=20001;fan=201;assert(gpu_poll()==4);sample(4200,6123,27,25);assert(metrics[19]==-1&&metrics[20]==-1&&metrics[21]==-1);
 graphics=2805;memclock=14001;fan=45;
 extra_error=3;assert(gpu_poll()==4);sample(4200,6123,27,25);assert(metrics[19]==-1&&metrics[20]==-1&&metrics[21]==-1);extra_error=0;
 extra_loss=1;assert(gpu_poll()==-1);sample(-1,-1,-1,-1);assert(metrics[19]==-1&&metrics[20]==-1&&metrics[21]==-1);extra_loss=0;
 // Recover on the same mock connection; name is cleared on GPU loss.
 assert(gpu_poll()==4);sample(4200,6123,27,25);assert(metrics[21]==45);

 // Zero is a valid observation; controller utilization is not VRAM occupancy.
 temp=0;power=0;busy=0;used=0;assert(gpu_poll()==4);sample(0,0,0,0);
 // Full range and unsigned division, including 128-bit numerator.
 total=UINT64_MAX;used=UINT64_MAX;assert(gpu_poll()==4);sample(0,0,0,100);
 total=0;used=0;temp=999;power=4000000;busy=101;assert(gpu_poll()==0);sample(-1,-1,-1,-1);
 temp=42;power=61234;busy=27;total=16ULL<<30;used=4ULL<<30;
 query_error=3;assert(gpu_poll()==0);sample(-1,-1,-1,-1);query_error=0;
 loss=1;assert(gpu_poll()==-1);sample(-1,-1,-1,-1);loss=0;assert(!gpuModelText[0]);
 assert(gpu_poll()==4);sample(4200,6123,27,25);now+=3501;gpu_copy_sample();assert(metrics[3]==-1&&metrics[6]==-1&&metrics[19]==-1&&metrics[20]==-1&&metrics[21]==-1&&!gpuModelText[0]);
 now+=1000;gpu_publish();gpuSequence++;gpu_copy_sample();assert(metrics[3]==-1&&metrics[19]==-1);gpuSequence++;gpu_copy_sample();assert(metrics[3]==4200);
 gpu_close();assert(shutdowns==1&&unloads==1);
 missing=1;assert(gpu_open());assert(gpu_poll()==3);sample(4200,-1,27,25);gpu_close();missing=0;
 init_error=1;assert(!gpu_open());assert(unloads==3&&shutdowns==2);init_error=0;
 handle_error=1;assert(!gpu_open());assert(shutdowns==3&&unloads==4);handle_error=0;
 missing_required=1;assert(!gpu_open());assert(unloads==5);missing_required=0;
 no_dll=1;assert(!gpu_open());assert(gpuStatus==2&&loads==5);no_dll=0;
 gpu_start();assert(gpuEvent==8);gpu_stop();assert(closed==2&&signaled==1&&gpuEvent==0);
 thread_err=1;gpu_start();assert(closed==3&&gpuEvent==0&&gpuStatus==6);
 // Name export is optional, bad/unterminated strings are never displayed.
 missing_extra=1;assert(gpu_open());assert(gpu_poll()==4);sample(4200,6123,27,25);assert(metrics[19]==-1&&metrics[20]==-1&&metrics[21]==-1);gpu_close();missing_extra=0;
 missing_name=1;assert(gpu_open());assert(gpu_poll()==4);sample(4200,6123,27,25);assert(!gpuModelText[0]);gpu_close();missing_name=0;
 for(name_mode=1;name_mode<=5;name_mode++){assert(gpu_open());assert(gpu_poll()==4);sample(4200,6123,27,25);if(name_mode==5)assert(strlen(gpuModelText)==95);else assert(!gpuModelText[0]);gpu_close();}
 name_mode=0;assert(gpu_open());assert(gpu_poll()==4);sample(4200,6123,27,25);assert(!strcmp(gpuModelText,"NVIDIA GeForce RTX 5080"));
 gpuSequence++;gpu_copy_sample();assert(!gpuModelText[0]);gpuSequence++;
 gpu_close();gpu_publish();gpu_copy_sample();assert(!gpuModelText[0]);
 puts("PASS: NVML ABI, System32-only load, 1000 samples, all four base metrics, optional clock domains and intended fan speed, zero/invalid values, VRAM calculation, missing DLL/exports, device errors, stale/coherent snapshots, cleanup, formatting and optional bounded GPU model name.");
}
