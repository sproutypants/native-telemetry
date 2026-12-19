// Linux mocks execute the exact Assembly. No mock code links into the PE.
#include <assert.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <stdio.h>
#include <math.h>
#define MS __attribute__((ms_abi))
extern MS int amd_read(void),amd_init(void);
extern MS unsigned amd_worker(void*);
extern MS void amd_cleanup(void),amd_copy_sample(void),amd_start(void),amd_stop(void);
extern MS const char* format_metric(unsigned);
extern void *amdCPU,*amdFree,*amdEvent;
extern uint8_t amdPMTable[];
extern int metrics[],amdTemperature,amdClock,amdPendingClock,amdSequence,amdStatus;
extern uint64_t amdStamp;
static unsigned reads,frees,allocs,mode,invalidHash,hashes,locked,loads,closed,callbackCount,initCount,uninitCount;
static unsigned waitCount,waitTarget,wrongFree,noAdmin,stopFlag;
static uint64_t tick=5000;
static void *pv[3],*mv[4],*cv[78];
static void **platform=pv,**manager=mv,**cpu=cv;
static uint8_t platformDLL[0x9200],deviceDLL[0xda400];
static const uint8_t deviceHash[32]={0x9f,0xca,0x84,0x35,0xfc,0xf2,0x54,0xee,0xb,0xa9,0x7e,0xc2,0xa0,0x88,0x1c,0x54,0x11,0x50,0x32,0x4,0x93,0xe3,0xab,0xf6,0x4e,0x95,0xa1,0xf7,0x50,0x7,0x80,0x61};
static const uint8_t platformHash[32]={0x39,0x25,0x3c,0xd1,0x8c,0x97,0x20,0x72,0xeb,0x23,0x75,0x3d,0x1f,0x3,0xac,0xd9,0x6f,0x78,0xa5,0xae,0x34,0xdd,0x51,0x5,0x96,0x94,0x54,0x28,0xc6,0x0,0xc,0x62};
static void *outstanding[3];
static void put64(uint8_t*p,uint64_t v){memcpy(p,&v,8);}
static uint64_t get64(const uint8_t*p){uint64_t v;memcpy(&v,p,8);return v;}
static MS void free_mock(void *p){
  for(unsigned i=0;i<3;i++)if(outstanding[i]==p){outstanding[i]=NULL;frees++;free(p);return;}
  assert(!"unexpected free");
}
static double clocks[]={0.0,4250.2,5102.7,3400.0,NAN};
static int clock_mode;
MS int ReadProcessMemory(void *process,const void *src,void *dst,size_t bytes,size_t *read){
  assert(process==(void*)-1 && src==clocks && bytes==sizeof clocks);
  if(clock_mode==3)return 0;
  memcpy(dst,src,bytes);*read=clock_mode==4?bytes-8:bytes;return 1;
}
static MS int get_pm(void *self,uint8_t *p){
  assert(self==&cpu && p==amdPMTable);reads++;
  for(unsigned i=0;i<0x188;i+=8)assert(get64(p+i)==(i>=0x118&&i<0x170?UINT64_C(0xbff0000000000000):0));
  assert(get64(p+0x188)==UINT64_C(0x5aa55aa55aa55aa5));
  if(mode!=5){
    const unsigned offs[]={0x170,0x100,0xe8}, widths[]={20,4,8};
    for(unsigned i=0;i<3;i++){
      assert(!outstanding[i]);
      uintptr_t begin=(uintptr_t)(outstanding[i]=malloc(3*widths[i]));assert(begin);allocs++;
      put64(p+offs[i],begin);put64(p+offs[i]+8,begin+2*widths[i]);put64(p+offs[i]+16,begin+3*widths[i]);
    }
    if(mode==6)put64(p+0x170+16,(uintptr_t)outstanding[0]+4100);
    if(mode==7)put64(p+0x100+8,(uintptr_t)outstanding[1]-4);
    if(mode==8){uintptr_t a=(uintptr_t)outstanding[0];put64(p+0x100,a);put64(p+0x108,a+4);put64(p+0x110,a+8);}
  }
  if(mode==4)p[0x188]=0;
  if(mode==1)return 5;
  if(mode==2)return 0;
  double t=mode==3?NAN:mode==9?200.0:34.74;
  memcpy(p+0x130,&t,8);
  unsigned n=clock_mode==1?257:clock_mode==2?0:5;
  memcpy(p+0xc8,&n,4);
  if(clock_mode!=5)put64(p+0xd8,(uintptr_t)clocks);
  return 0;
}
static MS unsigned char platform_init(void *self,void *b,unsigned c){assert(self==&platform&&!b&&!c);initCount++;return 1;}
static MS unsigned char platform_uninit(void*self){assert(self==&platform);uninitCount++;return 1;}
static MS void* get_manager(void *self){assert(self==&platform);return &manager;}
static MS void* get_device(void*self,unsigned t,unsigned i){assert(self==&manager&&!t&&!i);return &cpu;}
static MS int base_family(void*self,uint32_t*f){assert(self==&cpu);*f=15;return 0;}
static MS void *get_platform(void){return &platform;}
static MS void set_callback(void*p){callbackCount++;if(callbackCount%2)assert(p);else assert(!p);}
MS int IsUserAnAdmin(void){return !noAdmin;}
MS void* CreateEventW(void*a,int b,int c,void*d){assert(!a&&b==1&&!c&&!d);return (void*)10;}
MS void* CreateThread(void*a,size_t n,void*f,void*p,unsigned flags,void*id){assert(!a&&!n&&f&&!p&&!flags&&!id);return (void*)11;}
MS int SetEvent(void*h){assert(h==(void*)10);stopFlag=1;return 1;}
MS unsigned WaitForSingleObject(void*h,unsigned t){
  if(h==(void*)11){assert(t==5000&&stopFlag);return 0;}
  assert(h==(void*)10&&(t==0||t==1000));
  if(t==1000&&++waitCount>=waitTarget)return 0;
  return 258;
}
MS uint64_t GetTickCount64(void){return tick;}
MS int GetVersionExW(void*p){assert(*(uint32_t*)p==276);return 1;}
MS uint64_t VerSetConditionMask(uint64_t a,unsigned b,unsigned c){assert(!a&&b==0x80&&c==1);return 1;}
MS int VerifyVersionInfoW(uint8_t*p,unsigned t,uint64_t m){assert(*(uint32_t*)p==284&&p[282]==1&&t==0x80&&m==1);return 1;}
MS int NetWkstaGetInfo(void*s,unsigned n,void**p){static uint8_t a[32];assert(!s&&n==100);*p=a;return 0;}
MS int NetApiBufferFree(void*p){assert(p);return 0;}
MS void *CreateFileW(const uint16_t*p,unsigned a,unsigned s,void*b,unsigned o,unsigned f,void*t){
  assert(a==0x80000000&&s==1&&!b&&o==3&&f==0x80&&!t);
  size_t n=0;while(p[n])n++;assert(n>12);
  unsigned id=(p[n-10]=='D'?1:2);locked|=id;return (void*)(uintptr_t)id;
}
MS int GetFileSizeEx(void*h,int64_t*p){assert(h==(void*)1||h==(void*)2);*p=64;return 1;}
MS void *CreateFileMappingW(void*h,void*a,unsigned prot,unsigned hi,unsigned lo,void*n){assert(!a&&prot==2&&!hi&&!lo&&!n);return (void*)((uintptr_t)h+2);}
MS void *MapViewOfFile(void*h,unsigned a,unsigned hi,unsigned lo,size_t n){assert(a==4&&!hi&&!lo&&!n);return (void*)((uintptr_t)h+2);}
MS int UnmapViewOfFile(void*h){assert(h==(void*)5||h==(void*)6);return 1;}
MS int CryptHashCertificate2(uint16_t*alg,unsigned flags,void*r,void*p,unsigned size,void*out,unsigned*n){
  assert(alg[0]=='S'&&!flags&&!r&&size==64&&*n==32);hashes++;
  memcpy(out,p==(void*)5?deviceHash:platformHash,32);if(invalidHash)memset(out,0,32);return 1;
}
MS int CloseHandle(void*h){
  uintptr_t v=(uintptr_t)h;
  assert((v>=1&&v<=4)||v==10||v==11);
  if(v<=2)locked&=~v;
  closed++;return 1;
}
MS int SetDefaultDllDirectories(unsigned x){assert(x==0xc00&&locked==3);return 1;}
MS void* AddDllDirectory(void*p){assert(p);return (void*)7;}
MS int RemoveDllDirectory(void*p){assert(p==(void*)7);return 1;}
MS void* LoadLibraryExW(void*p,void*h,unsigned f){assert(p&&!h&&f==0xd00&&locked==3);return loads++%2?platformDLL:deviceDLL;}
MS void* GetModuleHandleW(void*p){assert(p);return (void*)8;}
MS int FreeLibrary(void*h){assert(h==platformDLL||h==deviceDLL);return 1;}
MS void* GetProcAddress(void*h,const char*n){
  if(h==(void*)8){assert(!strcmp(n,"free"));return wrongFree?(void*)1:free_mock;}
  if(h==deviceDLL){assert(!strcmp(n,"?SetErrorReportFunc@@YAXP6AXHQEBDPEAD@Z@Z"));return set_callback;}
  assert(h==platformDLL&&!strcmp(n,"GetPlatform"));return get_platform;
}
static void release_bad(void){for(unsigned i=0;i<3;i++)if(outstanding[i])free_mock(outstanding[i]);}
int main(void){
  pv[0]=platform_init;pv[1]=platform_uninit;pv[2]=get_manager;mv[3]=get_device;cv[22]=base_family;cv[77]=get_pm;
  put64(platformDLL+0x9180,(uintptr_t)free_mock);put64(deviceDLL+0xda308,(uintptr_t)free_mock);
  invalidHash=1;assert(amd_init()!=0&&amdStatus==3&&!loads);amd_cleanup();assert(!locked);
  invalidHash=0;wrongFree=1;assert(amd_init()!=0&&amdStatus==3&&loads==2&&!initCount);amd_cleanup();assert(!locked);
  wrongFree=0;assert(!amd_init()&&initCount==1&&callbackCount==1&&!locked&&hashes==5);
  for(unsigned i=0;i<10000;i++)assert(amd_read()==3474&&amdPendingClock==5103);
  assert(frees==allocs&&frees==30000);
  for(clock_mode=1;clock_mode<=5;clock_mode++)assert(amd_read()==3474&&amdPendingClock==-1);
  clock_mode=0;
  clocks[2]=20000;assert(amd_read()==3474&&amdPendingClock==4250);clocks[2]=5102.7;
  for(mode=1;mode<=3;mode++)assert(amd_read()==-1&&allocs==frees);
  mode=9;assert(amd_read()==-1&&allocs==frees);
  mode=5;assert(amd_read()==3474&&allocs==frees);
  for(mode=4;mode<=8;mode++)if(mode!=5){unsigned before=frees;assert(amd_read()==-2&&before==frees);release_bad();}
  assert(allocs==frees);
  amd_cleanup();assert(uninitCount==1&&callbackCount==2);
  mode=0;waitTarget=3;amdEvent=(void*)10;unsigned old=reads;
  assert(!amd_worker(NULL)&&reads==old+3&&frees==allocs&&uninitCount==2&&callbackCount==4);
  assert(amdTemperature==-1);
  amdTemperature=3474;amdClock=5103;amdStamp=tick;amd_copy_sample();assert(metrics[0]==3474&&metrics[18]==5103&&!strcmp(format_metric(18),"5103 MHz"));
  amdSequence++;amd_copy_sample();assert(metrics[0]==-1&&metrics[18]==-1);amdSequence++;amd_copy_sample();assert(!strcmp(format_metric(0),"34.74 \xb0""C"));
  tick+=3501;amd_copy_sample();assert(metrics[0]==-1&&metrics[18]==-1&&!strcmp(format_metric(0),"N/A"));
  noAdmin=1;amd_start();assert(amdStatus==2);noAdmin=0;amd_start();amd_stop();assert(stopFlag);
  printf("PASS: 10000 repeated PMTable samples, %u matched allocations/frees, invalid returns, missing value, NaN, range, no allocations, canary, oversized/malformed/aliased vectors, SDK hash mismatch, allocator mismatch, worker stop, stale/coherent sample, bounded current-frequency scan, missing/unreadable arrays, formatter and elevation.\n",allocs);
}
