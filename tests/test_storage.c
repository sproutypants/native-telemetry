#include <assert.h>
#include <stdint.h>
#include <math.h>
#include <stdio.h>
#include <string.h>
#define MS __attribute__((ms_abi))
extern int32_t metrics[29],storagePending[42],storageDisplay[42];
extern void MS storage_poll_counters(void),storage_poll_volumes(void),storage_close(void);
extern void MS storage_publish(void),storage_copy_sample(void);
extern int MS storage_convert(unsigned,double);
static uint64_t clock_ms=10000;
static int added,closed,fail_collect,fail_counter,fail_volume;
static unsigned mask=(1u<<2)|(1u<<3)|(1u<<4);
static double samples[]={1048576.0,524288.0,200.0,50.0,0.00015,0.00125,1.25};
static const char *names[]={"Disk Read Bytes/sec","Disk Write Bytes/sec","Disk Reads/sec","Disk Writes/sec","Avg. Disk sec/Read","Avg. Disk sec/Write","Avg. Disk Queue Length"};
typedef struct { unsigned status,pad; double value; } CounterValue;
int MS PdhOpenQueryA(const char *log,uint64_t data,uint64_t *query){assert(!log&&!data);*query=99;added=0;return 0;}
int MS PdhAddEnglishCounterA(uint64_t query,const char *path,uint64_t data,uint64_t *handle){
 assert(query==99&&!data&&added<7);assert(!strncmp(path,"\\PhysicalDisk(_Total)\\",22));assert(!strcmp(path+22,names[added]));*handle=(uint64_t)++added;return 0;
}
int MS PdhCollectQueryData(uint64_t q){assert(q==99);return fail_collect;}
int MS PdhGetFormattedCounterValue(uint64_t h,unsigned f,void *type,CounterValue *v){
 assert(h>=1&&h<=7&&f==0x1200&&!type);v->status=(fail_counter==(int)h)?0xc0000bba:1;v->value=samples[h-1];return 0;
}
int MS PdhCloseQuery(uint64_t q){assert(q==99);++closed;return 0;}
unsigned MS GetLogicalDrives(void){return mask;}
unsigned MS GetDriveTypeA(const char *root){assert(root[1]==':'&&root[2]=='\\'&&!root[3]);return root[0]=='E'?4:3;}
int MS GetDiskFreeSpaceExA(const char *root,uint64_t *free,uint64_t *total,uint64_t *all){
 if(fail_volume&&root[0]=='D')return 0;
 *total=(root[0]=='C'?1000ULL:2000ULL)<<30;
 *free=*total/4;*all=*free;return 1;
}
uint64_t MS GetTickCount64(void){return clock_ms;}
uint64_t MS CreateEventW(void*a,int b,int c,void*d){(void)a;(void)b;(void)c;(void)d;return 0;}
uint64_t MS CreateThread(void*a,uint64_t b,void*c,void*d,unsigned e,void*f){(void)a;(void)b;(void)c;(void)d;(void)e;(void)f;return 0;}
int MS CloseHandle(uint64_t h){(void)h;return 1;}
int MS SetEvent(uint64_t h){(void)h;return 1;}
int MS WaitForSingleObject(uint64_t h,unsigned ms){(void)h;(void)ms;return 0;}
void MS nvme_tick(void){}
int main(void){
 assert(storage_convert(0,1048576)==100);
 assert(storage_convert(2,123)==123);
 assert(storage_convert(4,0.00125)==125);
 assert(storage_convert(6,1.25)==125);
 assert(storage_convert(0,-1)==-1&&storage_convert(0,NAN)==-1&&storage_convert(0,INFINITY)==-1&&storage_convert(7,0)==-1);
 storage_poll_counters();for(int i=0;i<7;i++)assert(storagePending[i]==-1);
 storage_poll_counters();assert(storagePending[0]==100&&storagePending[1]==50&&storagePending[2]==200&&storagePending[3]==50&&storagePending[4]==15&&storagePending[5]==125&&storagePending[6]==125);
 fail_counter=3;storage_poll_counters();assert(storagePending[2]==-1&&storagePending[3]==50);fail_counter=0;
 storage_poll_volumes();assert(storagePending[7]==2&&storagePending[8]==0);
 assert(storagePending[10]=='C'&&storagePending[11]==250&&storagePending[12]==1000&&storagePending[13]==75);
 assert(storagePending[14]=='D'&&storagePending[15]==500&&storagePending[16]==2000&&storagePending[17]==75);
 fail_volume=1;storage_poll_volumes();assert(storagePending[14]=='D'&&storagePending[15]==-1&&storagePending[17]==-1);fail_volume=0;
 mask=0x3ffffff;storage_poll_volumes();assert(storagePending[7]==8&&storagePending[8]==17);
 mask=0;storage_poll_volumes();assert(storagePending[7]==-1);
 mask=(1<<2);storage_poll_volumes();storage_poll_counters();storage_publish();storage_copy_sample();assert(metrics[22]==100&&storageDisplay[7]==1&&storageDisplay[10]=='C');
 clock_ms+=3501;storage_copy_sample();assert(metrics[22]==-1&&storageDisplay[7]==-1);
 fail_collect=1;storage_poll_counters();assert(closed==1&&storagePending[0]==-1);fail_collect=0;
 storage_poll_counters();assert(storagePending[0]==-1);storage_poll_counters();assert(storagePending[0]==100);storage_close();assert(closed==2);
 puts("PASS: native PDH paths, warmup, units, missing/invalid samples, fixed volume capacity, display cap, stale snapshot, retry and cleanup.");
}
