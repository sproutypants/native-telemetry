// Linux host: execute the actual Windows x64 Assembly against API mocks.
// No this-source C code is linked into the shipped Windows binary.
#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#define MS __attribute__((ms_abi))
extern MS int psu_matches_target(const uint16_t*,uint32_t),psu_exchange(unsigned),psu_open(void);
extern MS void psu_close(void);
extern MS int64_t psu_decode_linear11(unsigned);
extern int psuStatus,psuPoisoned,metrics[],psuPublished[],psuPendingValues[];
extern unsigned psuSeq;
extern uint64_t psuStamp;
extern void *psuDevice,*psuIOEvent,*psuStopEvent;
extern MS void psu_copy_sample(void),psu_publish(void),psu_start(void),psu_stop(void);
extern MS int psu_worker(void*);
extern MS const char *format_metric(unsigned);
static uint64_t tick=5000;
static unsigned stops,cycles,targetCycles,retries,failOnce,listsClosed,handshakes;

static unsigned indexNow,opened,closed,writes,reads,cancels,errors,mode,wrongCaps,wrongId,sharing;
static unsigned char last[65],previous[65];
static unsigned staleCount,flushes;
static void *pendingBuf;
static unsigned pendingIsRead;
static void wide(uint16_t *out,const char *s){while((*out++=(unsigned char)*s++));}
MS void HidD_GetHidGuid(void*p){memset(p,0,16);}
MS void* SetupDiGetClassDevsW(void*g,void*a,void*b,unsigned f){assert(g&&!a&&!b&&f==0x12);return (void*)10;}
MS int SetupDiEnumDeviceInterfaces(void*h,void*d,void*g,unsigned idx,void*p){
 assert(h==(void*)10&&!d&&g&&*(uint32_t*)p==32);indexNow=idx;return idx<2;
}
MS int SetupDiGetDeviceInterfaceDetailW(void*h,void*i,void*d,unsigned n,unsigned*r,void*p){
 assert(h==(void*)10&&i&&*(uint32_t*)d==8&&n==8192&&!p);*r=120;
 wide((uint16_t*)((char*)d+4),indexNow?"\\\\?\\HID#VID_1B1C&PID_1C1F#test":"\\\\?\\HID#VID_1234&PID_5678#other");return 1;
}
MS int SetupDiDestroyDeviceInfoList(void*h){assert(h==(void*)10);listsClosed++;return 1;}
MS void* CreateFileW(uint16_t*p,unsigned acc,unsigned share,void*sec,unsigned disp,unsigned flags,void*tpl){
 assert(psu_matches_target(p,4094)&&acc==0xc0000000&&!share&&!sec&&disp==3&&flags==0x40000000&&!tpl);
 opened++;if(sharing){errors=32;return (void*)-1;}return (void*)20;
}
MS unsigned char HidD_GetAttributes(void*h,uint8_t*p){
 assert(h==(void*)20&&*(uint32_t*)p==12);uint16_t a=0x1b1c,b=wrongId?0:0x1c1f;memcpy(p+4,&a,2);memcpy(p+6,&b,2);return 1;
}
MS unsigned char HidD_GetPreparsedData(void*h,void**p){assert(h==(void*)20);*p=(void*)21;return 1;}
MS unsigned char HidD_FreePreparsedData(void*p){assert(p==(void*)21);return 1;}
MS unsigned HidP_GetCaps(void*p,uint16_t*cap){assert(p==(void*)21);cap[1]=0xff00;cap[2]=wrongCaps?64:65;cap[3]=65;return 0x110000;}
MS void* CreateEventW(void*a,int manual,int state,void*n){assert(!a&&manual&&!state&&!n);return (void*)30;}
MS void* CreateThread(void*a,size_t n,void*f,void*p,unsigned flags,void*id){assert(!a&&!n&&f&&!p&&!flags&&!id);return (void*)40;}
MS int SetEvent(void*h){assert(h==(void*)30);stops++;return 1;}
MS uint64_t GetTickCount64(void){return tick;}
MS unsigned WaitForSingleObject(void*h,unsigned t){
 if(h==(void*)40){assert(t==5000&&stops);return 0;}
 assert(h==(void*)31||h==(void*)30);
 if(t==10000){retries++;assert(!psuDevice&&!psuIOEvent);psu_copy_sample();assert(metrics[8]==-1);if(failOnce){failOnce=0;mode=0;return 258;}return 0;}
 if(t==1000){
   cycles++;psu_copy_sample();
   assert(metrics[7]==11500&&metrics[8]==12200&&metrics[9]==4700&&metrics[10]==4500&&metrics[11]==0);
   assert(!strcmp(format_metric(7),"115.00 V"));
   assert(!strcmp(format_metric(8),"122.00 W"));
   assert(!strcmp(format_metric(9),"47.00 \xb0""C"));
   assert(!strcmp(format_metric(10),"45.00 \xb0""C"));
   assert(!strcmp(format_metric(11),"0 RPM"));
   tick+=1000;
   return cycles>=targetCycles?0:258;
 }
 assert(t==0);return 258;
}
MS unsigned char HidD_FlushQueue(void*h){assert(h==(void*)20);flushes++;return 1;}
MS int CloseHandle(void*h){assert(h==(void*)20||h==(void*)30||h==(void*)40);closed++;return 1;}
MS int ResetEvent(void*h){assert(h==(void*)30);return 1;}
MS unsigned GetLastError(void){return errors;}
static void fill_reply(void*p){
 uint8_t *b=p;memset(b,0,65);b[1]=last[1];b[2]=last[2];
 switch(last[2]){case 0xee:b[3]=122;break;case 0x88:b[3]=115;break;case 0x8d:b[3]=47;break;case 0x8e:b[3]=45;break;default:b[3]=0;break;}
 if(mode==1)b[2]=0;
 if(mode==2)b[2]=0x99;
 if(mode==5)b[0]=1;
 if(mode==7 && staleCount++==0){b[1]=previous[1];b[2]=previous[2];}
 if(mode==8){b[1]=previous[1];b[2]=previous[2];}
}
MS int WriteFile(void*h,const uint8_t*p,unsigned n,unsigned*r,void*ov){
 assert(h==(void*)20&&n==65&&ov&&((void**)ov)[3]==(void*)30);
 assert(p[0]==0);
 if(p[1]==0xfe){assert(p[2]==3);handshakes++;}else {assert(p[1]==3);assert(p[2]==0xee||p[2]==0x88||p[2]==0x8d||p[2]==0x8e||p[2]==0x90);}
 for(unsigned i=3;i<65;i++)assert(p[i]==0);
 memcpy(previous,last,65);memcpy(last,p,65);writes++;
 if(mode==3||mode==4||mode==9){pendingIsRead=0;pendingBuf=(void*)p;errors=997;*r=0;return 0;}
 *r=65;return 1;
}
MS int ReadFile(void*h,void*p,unsigned n,unsigned*r,void*ov){
 assert(h==(void*)20&&n==65&&ov&&((void**)ov)[3]==(void*)30);
 reads++;
 if(mode==3){pendingIsRead=1;pendingBuf=p;errors=997;*r=0;return 0;}
 fill_reply(p);*r=mode==6?64:65;return 1;
}
MS int GetOverlappedResultEx(void*h,void*ov,unsigned*r,unsigned timeout,int alertable){
 assert(h==(void*)20&&ov&&timeout==1000&&!alertable);
 if(mode==4){errors=cancels?995:258;return 0;}
 if(mode==9){errors=258;return 0;}
 assert(mode==3);if(pendingIsRead)fill_reply(pendingBuf);*r=65;return 1;
}
MS int CancelIoEx(void*h,void*ov){assert(h==(void*)20&&ov);cancels++;return 1;}
int main(void){
 uint16_t path[128];wide(path,"\\\\?\\hid#vid_1b1c&pid_1c1f#test");assert(psu_matches_target(path,128));
 for(unsigned i=0;i<65536;i++){
   int exp=(int)(i>>11);if(exp&16)exp-=32;
   int mant=(int)(i&2047);if(mant&1024)mant-=2048;
   int64_t expected=100LL*mant;
   if(exp>=0)expected*=1LL<<exp;else expected>>=-exp;
   assert(psu_decode_linear11(i)==expected);
 }
 wrongId=1;assert(!psu_open()&&psuStatus==3&&!writes);psu_close();wrongId=0;
 wrongCaps=1;assert(!psu_open()&&psuStatus==3&&!writes);psu_close();wrongCaps=0;
 sharing=1;assert(!psu_open()&&psuStatus==2&&!writes);psu_close();sharing=0;
 assert(psu_open()&&psuDevice==(void*)20&&psuIOEvent==(void*)30);
 assert(psu_exchange(0xfe)==0);
 assert(psu_exchange(0xee)==122&&psu_exchange(0x88)==115);
 unsigned w=writes;assert(psu_exchange(0x89)==-1&&psu_exchange(0x3b)==-1&&writes==w);
 mode=7;unsigned r=reads;assert(psu_exchange(0x8d)==47&&reads==r+2);
 mode=8;r=reads;assert(psu_exchange(0x90)==-2&&reads==r+3);
 mode=1;assert(psu_exchange(0x8e)==-1);
 mode=2;assert(psu_exchange(0xee)==-2);
 mode=3;assert(psu_exchange(0xee)==122);
 mode=4;assert(psu_exchange(0xee)==-2&&cancels==1);
 mode=5;assert(psu_exchange(0xee)==-2);mode=6;assert(psu_exchange(0xee)==-2);
 psu_close();assert(!psuDevice&&!psuIOEvent);
 mode=0;psuStopEvent=(void*)31;targetCycles=500;w=writes;unsigned h=handshakes;
 assert(psu_worker(NULL)==0&&cycles==500&&writes==w+2501&&handshakes==h+1);
 assert(!psuDevice&&!psuIOEvent);psu_copy_sample();assert(metrics[8]==-1);
 // A transport failure invalidates the entire set and reconnects.
 mode=2;failOnce=1;targetCycles=501;assert(!psu_worker(NULL)&&retries==1&&cycles==501&&!psuDevice);
 // Direct publisher/consumer tests: coherent, odd sequence, stale.
 int vals[]={11500,12200,4700,4500,0};memcpy(psuPendingValues,vals,sizeof vals);
 psu_publish();psu_copy_sample();assert(metrics[8]==12200);
 psuSeq++;psu_copy_sample();assert(metrics[8]==-1);psuSeq++;
 tick+=3501;psu_copy_sample();assert(metrics[8]==-1);
 // Stop event/thread ownership mock. No actual new host thread created.
 psu_start();psu_stop();assert(stops==1);
 // Pathological cancellation: do not reuse data or handles.
 mode=9;assert(psu_open());assert(psu_exchange(0xfe)==-2&&psuPoisoned);
 unsigned old=closed;psu_close();assert(closed==old&&psuDevice&&psuIOEvent);
 printf("PASS: all 65536 LINEAR11 words; ID/caps/exclusive-open guards; telemetry whitelist; stale replies, invalid reports, immediate/pending I/O and cancellation; 500 full scans (%u requests), coherent publication, formatting, reconnect, stale expiry, shutdown and pending-buffer quarantine.\n",writes);
}
