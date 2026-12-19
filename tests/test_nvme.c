#include <stdint.h>
#include <stdio.h>
#include <assert.h>
#include <string.h>
#define MS __attribute__((ms_abi))
extern int32_t nvmePending[74],nvmeDisplay[74];
extern int MS nvme_parse_health(const void *,unsigned,void *);
extern void MS nvme_poll(void),nvme_publish(void),nvme_copy_sample(void),nvme_tick(void);
static int opened,closed,lists,destroyed,access_retries,smart_queries;
static int require_read,fail_namespace,fail_all,fail_list,number_of_devices=2;
static unsigned access_flags,current_index;
static uint64_t clock_ms=1000;
static unsigned char page[560];
static void w32(unsigned char *p,uint32_t x){memcpy(p,&x,4);}
static void w64(unsigned char *p,uint64_t x){memcpy(p,&x,8);}
static uint32_t r32(const void *p){uint32_t x;memcpy(&x,p,4);return x;}
static void make_page(void){
 memset(page,0,sizeof(page));
 w32(page,48);w32(page+4,48);w32(page+8,3);w32(page+12,2);
 w32(page+24,40);w32(page+28,512);
 unsigned char *l=page+48;
 l[1]=310&255;l[2]=310>>8;l[3]=100;l[5]=0;
 w64(l+128,12345);w64(l+144,7);w64(l+160,0);
}
uint64_t MS SetupDiGetClassDevsW(const void*g,void*a,void*b,unsigned f){
 assert(r32(g)==0x53f56307&&!a&&!b&&f==0x12);if(fail_list)return UINT64_MAX;lists++;return 12;
}
int MS SetupDiEnumDeviceInterfaces(uint64_t h,void*d,const void*g,unsigned i,void*out){
 assert(h==12&&!d&&r32(g)==0x53f56307&&r32(out)==32);
 if(i>=(unsigned)number_of_devices)return 0;
 current_index=i;return 1;
}
int MS SetupDiGetDeviceInterfaceDetailW(uint64_t h,void*d,void*out,unsigned cap,unsigned*ret,void*unused){
 assert(h==12&&d&&r32(out)==8&&cap==8192&&!unused);
 uint16_t *path=(uint16_t*)((unsigned char*)out+4);path[0]=(uint16_t)('0'+current_index);path[1]=0;*ret=8;return 1;
}
uint64_t MS CreateFileW(const uint16_t *name,unsigned access,unsigned share,void *sec,unsigned open,unsigned flags,void *template){
 assert(name[0]=='0'+current_index&&(access==0||access==0x80000000)&&share==3&&!sec&&open==3&&!flags&&!template);
 access_flags=access;opened++;if(access)access_retries++;return 100+current_index;
}
int MS CloseHandle(uint64_t h){assert(h>=100);closed++;return 1;}
int MS SetupDiDestroyDeviceInfoList(uint64_t h){assert(h==12);destroyed++;return 1;}
uint64_t MS GetTickCount64(void){return clock_ms;}
int MS DeviceIoControl(uint64_t h,unsigned code,const void *in,unsigned insz,void*out,unsigned outsz,unsigned*ret,void*overlap){
 assert(h==100+current_index&&!overlap);
 if(code==0x2d1080){assert(!in&&!insz&&outsz==12);memset(out,0,12);w32((unsigned char*)out+4,current_index);*ret=12;return 1;}
 assert(code==0x2d1400);
 const unsigned char *q=in;
 if(r32(q)==0){
   assert(insz==12&&outsz==4096);
   memset(out,0,4096);unsigned char *p=out;w32(p,36);w32(p+4,80);
   w32(p+16,36);w32(p+28,current_index==1?11:17);
   memcpy(p+36,"Samsung SSD 9100 PRO 1TB",24);*ret=80;return 1;
 }
 assert(insz==560&&outsz==560&&in==out);
 unsigned prop=r32(q);assert(prop==49||prop==50);
 assert(r32(q+4)==0&&r32(q+8)==3&&r32(q+12)==2&&r32(q+16)==2&&r32(q+24)==40&&r32(q+28)==512&&r32(q+44)==1);
 ++smart_queries;
 if(fail_all||(require_read&&!access_flags)||(fail_namespace&&prop==50))return 0;
 memcpy(out,page,sizeof(page));*ret=sizeof(page);return 1;
}
int main(void){
 make_page();int32_t r[24];memset(r,0xff,sizeof(r));
 assert(nvme_parse_health(page,sizeof(page),r)==1);
 assert(r[1]==37&&r[2]==0&&r[3]==100&&r[4]==0&&r[5]==12345&&r[6]==7&&r[7]==0);
 for(unsigned n=0;n<560;n++){memset(r,0xff,sizeof(r));assert(nvme_parse_health(page,n,r)==0&&r[1]==-1);}
 w32(page+24,0xffffffff);assert(!nvme_parse_health(page,sizeof(page),r));
 make_page();w32(page+28,1024);assert(!nvme_parse_health(page,sizeof(page),r));
 make_page();w32(page+8,2);assert(!nvme_parse_health(page,sizeof(page),r));
 make_page();page[49]=page[50]=0;page[51]=101;page[53]=255;page[48]=4;
 memset(r,0xff,sizeof(r));assert(nvme_parse_health(page,sizeof(page),r));assert(r[1]==-1&&r[2]==255&&r[3]==-1&&r[4]==4&&r[5]==12345);
 // Media-error counter high half must not truncate: offset 168 in SMART page.
 w64(page+48+168,1);memset(r,0xff,sizeof(r));assert(nvme_parse_health(page,sizeof(page),r)&&r[7]==-1);
 make_page();require_read=1;fail_namespace=1;nvme_poll();
 assert(nvmePending[0]==1&&nvmePending[2]==0&&nvmePending[3]==37&&nvmePending[4]==0&&nvmePending[5]==100);
 assert(!strcmp((char*)&nvmePending[10],"Samsung SSD 9100 PRO 1TB"));
 assert(opened==closed&&lists==destroyed&&access_retries==1&&smart_queries==4);
 nvme_publish();nvme_copy_sample();assert(nvmeDisplay[0]==1&&nvmeDisplay[3]==37);
 clock_ms+=15001;nvme_copy_sample();assert(nvmeDisplay[0]==-1);
 fail_all=1;nvme_poll();assert(nvmePending[0]==1&&nvmePending[3]==-1&&nvmePending[4]==-1);
 fail_all=0;require_read=0;fail_namespace=0;number_of_devices=6;nvme_poll();assert(nvmePending[0]==3&&nvmePending[1]==2);
 fail_list=1;nvme_poll();assert(nvmePending[0]==-1);fail_list=0;
 int before=lists;for(int i=0;i<11;i++)nvme_tick();assert(lists-before==3);
 assert(opened==closed&&lists==destroyed);
 puts("PASS: SMART log bounds, temperatures, saturated wear, invalid counters, NVMe enumeration, read-only fallback, retained events, cleanup, sampling cadence and stale snapshots.");
}
