#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <assert.h>
#define MS __attribute__((ms_abi))
extern MS void emi_sample(void);
extern MS void emi_close(void);
extern MS const char *format_metric(unsigned);
extern int32_t metrics[12];
static int discovery, closed, reads, fail, deny;
static unsigned device_index;
static uintptr_t live;
static unsigned opened;
static int padded, package_first, near_match;
static void u16(void *p, uint16_t x) {memcpy(p,&x,2);}
static void u32(void *p, uint32_t x) {memcpy(p,&x,4);}
static unsigned wide(void *p,const char *s) {
  unsigned n=0;do{u16((char*)p+2*n,(uint16_t)(unsigned char)s[n]);}while(s[n++]);return n*2;
}
static unsigned name(char *meta,unsigned offset,const char *s){
  unsigned n=wide(meta+offset+6,s);
  if(padded){assert(n<=100);n=100;}
  u16(meta+offset+4,n);return offset+6+n;
}
MS void *SetupDiGetClassDevsW(const uint8_t *g,void *e,void *w,unsigned f){
  assert(g[0]==0x44 && g[15]==0x53 && !e && !w && f==0x12);
  discovery++;return (void*)11;
}
MS int SetupDiEnumDeviceInterfaces(void *h,void *d,const void *g,unsigned i,void *p){
  assert(h==(void*)11 && !d && g && *(uint32_t*)p==32); device_index=i;return i<2;
}
MS int SetupDiGetDeviceInterfaceDetailW(void *h,void *i,void *d,unsigned n,unsigned *r,void *p){
  assert(h==(void*)11 && i && n==8192 && *(uint32_t*)d==8 && !p);
  *r=4+wide((char*)d+4,device_index?"package":"core");return 1;
}
MS int SetupDiDestroyDeviceInfoList(void *h){assert(h==(void*)11);return 1;}
MS void *CreateFileW(const uint16_t *p,uint32_t access,unsigned share,void *sec,unsigned open,unsigned flags,void *t) {
  assert(access==0x80000000 && share==3 && !sec && open==3 && !flags && !t);
  if(deny)return (void*)-1;
  assert(!live);live=p[0]=='c'?12:13;opened++;return (void*)live;
}
MS int CloseHandle(void *h){assert((uintptr_t)h==live && live);live=0;closed++;return 1;}
MS int DeviceIoControl(void *h,unsigned c,void *in,unsigned ins,void *out,unsigned outs,unsigned *r,void *ov){
  assert((uintptr_t)h==live && !in && !ins && !ov);
  char meta[512]={0};unsigned size,count=live==12?1:2;
  wide(meta,"Microsoft");wide(meta+32,"PPM");u16(meta+66,count);
  const char *pkg=near_match?"RAPL_Package0_PKG_EXTRA":"RAPL_Package0_PKG";
  if(count==2 && package_first){
    size=name(meta,68,pkg);
    size=name(meta,size,"RAPL_Package0_Core0_CORE");
  }else{
    size=name(meta,68,"RAPL_Package0_Core0_CORE");
    if(count==2)size=name(meta,size,pkg);
  }
  switch(c){
    case 0x224000:assert(outs==2);u16(out,2);*r=2;return 1;
    case 0x224004:assert(outs==4);u32(out,size);*r=4;return 1;
    case 0x224008:assert(outs==size);memcpy(out,meta,size);*r=size;return 1;
    case 0x22400c:{
      assert(live==13 && outs==32);
      if(fail){fail=0;return 0;}
      uint64_t v[]={1000000ULL+100000ULL*reads,10000000ULL*reads,10000000000ULL+9000000000ULL*reads,10000000ULL*reads};
      if(package_first){uint64_t t=v[0];v[0]=v[2];v[2]=t;t=v[1];v[1]=v[3];v[3]=t;}
      memcpy(out,v,sizeof v);*r=32;reads++;return 1;}
    default:assert(0);return 0;
  }
}
static void check(const char *s){assert(!strcmp(format_metric(1),s));}
int main(int argc,char **argv){
  assert(argc==2);
  padded=strcmp(argv[1],"unpadded")!=0;
  package_first=!strcmp(argv[1],"padded-first");
  near_match=!strcmp(argv[1],"near-match");
  if(near_match){
    emi_sample();assert(metrics[1]==-1 && discovery==1 && !live && reads==0 && opened==(unsigned)closed);
    puts("PASS: padded package name with extra suffix rejected.");return 0;
  }
  printf("Metadata case: %s\n",argv[1]);
  check("N/A");
  emi_sample();assert(metrics[1]==-1 && discovery==1 && closed==1 && live==13 && reads==1);check("N/A");
  emi_sample();assert(metrics[1]==3240 && discovery==1 && live==13 && reads==2);check("32.40 W");
  metrics[1]=5;check("0.05 W");
  metrics[1]=11005;check("110.05 W");
  metrics[2]=45;assert(!strcmp(format_metric(2),"45 %"));
  emi_sample();assert(metrics[1]==3240 && reads==3);
  fail=1;emi_sample();assert(metrics[1]==-1 && live==0 && closed==2);check("N/A");
  for(int i=0;i<9;i++){emi_sample();assert(discovery==1 && metrics[1]==-1);}
  emi_sample();assert(discovery==2 && live==13 && metrics[1]==-1);
  emi_sample();assert(metrics[1]==3240);check("32.40 W");
  emi_close();assert(!live && opened==(unsigned)closed);
  deny=1;emi_sample();assert(metrics[1]==-1 && !live && discovery==3);check("N/A");
  puts("PASS: package discovery by exact name, skipped core-only device, reversed channel order, cached handle, sample baseline, watt formatting, I/O failure, reconnect, access denial and cleanup.");
  return 0;
}
