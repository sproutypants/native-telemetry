#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#define MS __attribute__((ms_abi))
extern void MS ram_sample(void),ram_init(void);
extern int MS ram_parse_smbios(const void *,unsigned),ram_gib100(uint64_t);
extern const char * MS format_metric(unsigned);
extern int32_t metrics[18];
static uint64_t total=64ULL<<30,avail=48ULL<<30;
static int sample_fail,heap_fail,table_fail,read_fail,allocs,frees;
static unsigned char table[1024];
static unsigned len=8;
static void w16(unsigned char *p,unsigned v){p[0]=(unsigned char)v;p[1]=(unsigned char)(v>>8);}
static void w32(unsigned char *p,unsigned v){w16(p,v);w16(p+2,v>>16);}
static void begin(void){memset(table,0,sizeof(table));table[1]=3;table[2]=7;len=8;}
static void dimm(unsigned size,unsigned type,unsigned speed,unsigned ext,unsigned rec_len){
 unsigned char *p=table+len;memset(p,0,rec_len+2);p[0]=17;p[1]=(unsigned char)rec_len;
 if(rec_len>=0x0e)w16(p+0x0c,size);
 if(rec_len>=0x13)p[0x12]=(unsigned char)type;
 if(rec_len>=0x22)w16(p+0x20,speed);
 if(rec_len>=0x5c)w32(p+0x58,ext);
 len+=rec_len;
 // string-set: "DIMM", NUL, NUL
 memcpy(table+len,"DIMM\0",6);len+=6;
}
static void end(void){table[len++]=127;table[len++]=4;table[len++]=0;table[len++]=0;table[len++]=0;table[len++]=0;w32(table+4,len-8);}
typedef struct{uint32_t length,load;uint64_t total,avail,other[5];} Mem;
int MS GlobalMemoryStatusEx(Mem *p){assert(p->length==sizeof(Mem)&&sizeof(Mem)==64);if(sample_fail)return 0;p->total=total;p->avail=avail;p->load=25;return 1;}
unsigned MS GetSystemFirmwareTable(unsigned sig,unsigned id,void *out,unsigned n){assert(sig==0x52534d42&&id==0);if(table_fail)return 0;if(!out){assert(n==0);return len;}assert(n==len);if(read_fail)return len-1;memcpy(out,table,len);return len;}
void * MS GetProcessHeap(void){return (void*)123;}
void * MS HeapAlloc(void *h,unsigned flags,uint64_t n){assert(h==(void*)123&&!flags&&n==len);if(heap_fail)return NULL;allocs++;return malloc((size_t)n);}
int MS HeapFree(void *h,unsigned flags,void *p){assert(h==(void*)123&&!flags&&p);frees++;free(p);return 1;}
int main(void){
 begin();dimm(0x7fff,0x22,6000,0,0x5c);dimm(0,0x22,0,0,0x5c);dimm(0x7fff,0x22,6000,0,0x5c);end();
 assert(ram_parse_smbios(table,len)==6000);
 ram_init();
 assert(metrics[12]==1600&&metrics[13]==4800&&metrics[14]==6400&&metrics[15]==2500&&metrics[16]==6000&&metrics[17]==300000);
 assert(!strcmp(format_metric(12),"16.00 GiB")&&!strcmp(format_metric(15),"25.00 %")&&!strcmp(format_metric(16),"6000 MT/s")&&!strcmp(format_metric(17),"3000.00 MHz"));
 assert(allocs==1&&frees==1);
 for(int i=0;i<1000;i++){avail=(uint64_t)i<<25;ram_sample();assert(metrics[13]==ram_gib100(avail));assert(metrics[12]==ram_gib100(total-avail));assert(metrics[15]==(int)((total-avail)*10000/total));}
 avail=total;ram_sample();assert(metrics[12]==0&&metrics[15]==0);
 avail=0;ram_sample();assert(metrics[13]==0&&metrics[15]==10000);
 avail=total+1;ram_sample();assert(metrics[12]==-1&&metrics[15]==-1);
 total=0;avail=0;ram_sample();assert(metrics[12]==-1);
 total=64ULL<<30;avail=48ULL<<30;sample_fail=1;ram_sample();assert(metrics[13]==-1);sample_fail=0;
 assert(ram_gib100(UINT64_MAX)==-1);
 // Mixed rate, unsupported type, unknown, malformed and truncated firmware.
 begin();dimm(0x7fff,0x22,6000,0,0x5c);dimm(0x7fff,0x22,5600,0,0x5c);end();assert(ram_parse_smbios(table,len)==-1);
 begin();dimm(0x7fff,0x1a,3200,0,0x5c);end();assert(ram_parse_smbios(table,len)==-1);
 begin();dimm(0x7fff,0x22,0,0,0x5c);end();assert(ram_parse_smbios(table,len)==-1);
 begin();dimm(0x7fff,0x22,0xffff,6600,0x5c);end();assert(ram_parse_smbios(table,len)==6600);
 assert(ram_parse_smbios(table,len-1)==-1);
 begin();dimm(0x7fff,0x22,0xffff,0,0x22);end();assert(ram_parse_smbios(table,len)==-1);
 begin();dimm(0x7fff,0x22,6000,0,0x5c);end();table[len-1]=42;assert(ram_parse_smbios(table,len)==-1);
 begin();dimm(0x7fff,0x22,6000,0,0x5c);end();table[9]=2;assert(ram_parse_smbios(table,len)==-1);
 begin();dimm(0,0x22,0,0,0x5c);end();assert(ram_parse_smbios(table,len)==-1);
 begin();dimm(0x7fff,0x22,6000,0,0x5c);end();
 read_fail=1;ram_init();assert(metrics[16]==-1&&metrics[17]==-1&&allocs==2&&frees==2);read_fail=0;
 heap_fail=1;ram_init();assert(metrics[16]==-1&&allocs==2);heap_fail=0;
 table_fail=1;ram_init();assert(metrics[12]==1600&&metrics[16]==-1);table_fail=0;
 ram_init();assert(metrics[16]==6000&&allocs==3&&frees==3);
 puts("PASS: native physical memory, 1000 samples, 0/full usage, failures, GiB arithmetic, DDR5 type/size/rate, mixed/unknown/truncated tables, extended speed, allocation cleanup and formatting.");
}
