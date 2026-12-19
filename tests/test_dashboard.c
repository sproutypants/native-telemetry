#include <stdint.h>
#include <stdio.h>
#include <assert.h>
#include <string.h>
#include <stdlib.h>
#define MS __attribute__((ms_abi))
extern int32_t metrics[29],clientRect[4],peakValues[24],storageDisplay[42],nvmeDisplay[74];
extern void MS history_record(void);
extern int MS history_get(int,int);
extern int MS history_range(int,int,int *);
extern int MS history_scale(int,int,int,int);
extern int MS ui_init(void);
extern int MS controls_create(void);
extern int MS control_draw(void*);
extern void MS update_pin_control(void);
extern int pin;
extern void MS cleanup_gdi(void);
extern void MS draw_dashboard(uint64_t);
typedef struct {int color,size,kind;} Obj;
static Obj obj[64];
static int nobj,deleted,fontsize=17,mono,color,pen,pointx,pointy;
static unsigned lines,rects,texts,model_draws,fallback_draws;
extern char gpuModelText[];
static FILE *svg;
static void bounds(int x,int y){assert(x>=0 && x<=clientRect[2]);assert(y>=0 && y<=clientRect[3]);}
static unsigned c(int x){return ((unsigned)x&255)*65536+((unsigned)x&0xff00)+((unsigned)x>>16);}
static uint64_t alloc(int rgb,int size,int kind){++nobj;assert(nobj<64);obj[nobj]=(Obj){rgb,size,kind};return nobj;}
uint64_t MS CreateSolidBrush(int rgb){return alloc(rgb,0,1);}
uint64_t MS CreatePen(int style,int width,int rgb){assert(style==0);return alloc(rgb,width,2);}
uint64_t MS CreateFontA(int h,int w,int e,int o,int weight,int i,int u,int s,int charset,int op,int cp,int q,int p,const char *face){
 (void)w;(void)e;(void)o;(void)weight;(void)i;(void)u;(void)s;(void)charset;(void)op;(void)cp;(void)q;(void)p;
 assert(h<0);return alloc(!strcmp(face,"Consolas"),-h,3);
}
int MS DeleteObject(uint64_t h){assert(h && h<=(unsigned)nobj);assert(obj[h].kind);obj[h].kind=0;++deleted;return 1;}
uint64_t MS SelectObject(uint64_t dc,uint64_t h){(void)dc;if(h==63){pen=0;return 63;}assert(h && h<=(unsigned)nobj);if(obj[h].kind==3){fontsize=obj[h].size;mono=obj[h].color;}else if(obj[h].kind==2)pen=obj[h].color;else abort();return 63;}
int MS SetTextColor(uint64_t dc,int rgb){(void)dc;color=rgb;return 1;}
int MS DwmSetWindowAttribute(uint64_t hwnd,int attr,const int *val,int sz){(void)hwnd;(void)attr;(void)val;assert(sz==4);return 0;}
int MS FillRect(uint64_t dc,int *r,uint64_t h){(void)dc;assert(h && obj[h].kind==1);bounds(r[0],r[1]);bounds(r[2],r[3]);assert(r[2]>r[0] && r[3]>r[1]);++rects;if(svg)fprintf(svg,"<rect x='%d' y='%d' width='%d' height='%d' fill='#%06x'/>\n",r[0],r[1],r[2]-r[0],r[3]-r[1],c(obj[h].color));return 1;}
int MS MoveToEx(uint64_t dc,int x,int y,void *p){(void)dc;(void)p;bounds(x,y);pointx=x;pointy=y;return 1;}
int MS LineTo(uint64_t dc,int x,int y){(void)dc;bounds(x,y);bounds(pointx,pointy);assert(x>=pointx);++lines;if(svg)fprintf(svg,"<path d='M%d %d L%d %d' stroke='#%06x' stroke-width='2'/>\n",pointx,pointy,x,y,c(pen));pointx=x;pointy=y;return 1;}
static void svg_text(int x,int y,const char *s,int n,int right){
 bounds(x,y);bounds(x,y+fontsize);++texts;
 if(!svg)return;
 fprintf(svg,"<text x='%d' y='%d' font-size='%d' font-family='%s' fill='#%06x' text-anchor='%s'>",x,y+fontsize,fontsize,mono?"monospace":"sans-serif",c(color),right?"end":"start");
 for(int j=0;j<n;j++){unsigned char ch=(unsigned char)s[j];if(ch==176)fputs("&#176;",svg);else if(ch=='&')fputs("&amp;",svg);else if(ch=='<')fputs("&lt;",svg);else fputc(ch,svg);}fputs("</text>\n",svg);
}
int MS TextOutA(uint64_t dc,int x,int y,const char *s,int n){(void)dc;assert(n==(int)strlen(s));assert(x+(int)(n*fontsize*(mono?.61:.55))<=clientRect[2]);svg_text(x,y,s,n,0);return 1;}
static int buttons, updated;
uint64_t MS CreateWindowExA(int ex,const char *cls,const char *label,int style,int x,int y,int w,int h,uint64_t parent,uint64_t id,uint64_t inst,void *param){
 (void)ex;(void)param;assert(!strcmp(cls,"BUTTON")&&label&&style==0x5001000b&&parent==1&&inst==1);assert(x>=12&&y==7&&w>=60&&h==24);assert(id==100||id==101||id==102);return (uint64_t)++buttons;
}
int MS SetWindowTextA(uint64_t h,const char *s){assert(h==1);assert(!strcmp(s,pin?"Always on top: On":"Always on top: Off"));++updated;return 1;}
int MS InvalidateRect(uint64_t h,void *r,int erase){assert(h==1&&!r&&!erase);return 1;}
int MS SetBkMode(uint64_t dc,int mode){(void)dc;assert(mode==1);return 1;}
typedef struct{int type,id,item,action,state,pad;uint64_t hwnd,dc;int rect[4];uint64_t data;} DrawItem;
int MS DrawTextA(uint64_t dc,const char *s,int n,int *r,unsigned flags){(void)dc;assert(n==-1);bounds(r[0],r[1]);bounds(r[2],r[3]);assert(r[2]>r[0] && r[3]>r[1]);if(!strncmp(s,"GPU / ",6)){assert(flags&0x8000);if(!strcmp(s,"GPU / NVIDIA GeForce RTX 5080"))model_draws++;else if(!strcmp(s,"GPU / NVIDIA"))fallback_draws++;}n=(int)strlen(s);svg_text(flags&2?r[2]:r[0],r[1],s,n,flags&2);return fontsize;}
int main(int argc,char **argv){
 int range[2];
 assert(history_get(0,59)==-1&&peakValues[0]==-1);
 assert(!history_range(0,10,range));
 metrics[0]=0;history_record();
 assert(peakValues[0]==0);
 assert(history_get(0,58)==-1 && history_get(0,59)==0);
 assert(history_range(0,10,range)&&range[0]==0&&range[1]==10);
 metrics[1]=9999;history_record();
 for(int i=1;i<=80;i++){metrics[0]=3000+i;metrics[1]=2500+i;metrics[8]=8000+i;history_record();}
 assert(history_get(0,0)==3021&&history_get(0,59)==3080&&peakValues[0]==3080&&peakValues[1]==9999);
 assert(history_get(16,0)==-1&&history_get(0,60)==-1);
 assert(history_range(0,10,range)&&range[0]==29&&range[1]==39);
 assert(history_scale(3400,29,39,60)==30);
 assert(history_scale(100,29,39,60)==0&&history_scale(5000,29,39,60)==60);
 metrics[0]=-1;history_record();assert(history_get(0,59)==-1&&peakValues[0]==3080);
 metrics[0]=3753;metrics[1]=2572;metrics[2]=3;metrics[7]=11500;metrics[8]=9400;metrics[9]=4700;metrics[10]=4525;metrics[11]=0;history_record();
 for(int i=0;i<40;i++){metrics[0]=3600+(i*23)%210;metrics[1]=2400+(i*71)%900;metrics[8]=8500+(i*283)%3100;metrics[3]=3800+(i*100)%1100;metrics[4]=2200+(i*193)%3400;metrics[5]=17;metrics[6]=12;metrics[12]=1234+(i*3)%82;metrics[13]=6370-metrics[12];metrics[14]=6370;metrics[15]=metrics[12]*10000/6370;metrics[16]=6000;metrics[17]=300000;metrics[18]=5170;metrics[19]=2810;metrics[20]=14001;metrics[21]=0;metrics[22]=250+i*120;metrics[23]=40+i*30;metrics[24]=250;metrics[25]=50;metrics[26]=7;metrics[27]=12;metrics[28]=3;history_record();}
 storageDisplay[7]=2;storageDisplay[10]=67;storageDisplay[11]=640;storageDisplay[12]=931;storageDisplay[13]=31;storageDisplay[14]=68;storageDisplay[15]=20;storageDisplay[16]=2000;storageDisplay[17]=99;
 nvmeDisplay[0]=1;nvmeDisplay[2]=0;nvmeDisplay[3]=37;nvmeDisplay[4]=0;nvmeDisplay[5]=100;nvmeDisplay[6]=0;nvmeDisplay[7]=900;nvmeDisplay[8]=12;nvmeDisplay[9]=0;strcpy((char*)&nvmeDisplay[10],"Samsung SSD 9100 PRO 1TB");
 assert(ui_init());
 clientRect[2]=864;clientRect[3]=1260;
 draw_dashboard(1);
 assert(lines>195&&rects>20&&texts>20&&model_draws==1);
 if(argc==2){svg=fopen(argv[1],"w");assert(svg);}
 if(svg)fprintf(svg,"<svg xmlns='http://www.w3.org/2000/svg' width='944' height='1306' viewBox='0 0 944 1306'><rect width='944' height='1306' fill='#0b0f16'/>\n");
 clientRect[2]=944;clientRect[3]=1270;
 assert(controls_create()&&buttons==3);
 DrawItem item={4,100,0,0,16,0,1,1,{0,0,146,24},0};
 if(svg)fputs("<g transform='translate(12 7)'>",svg);
 assert(control_draw(&item));
 if(svg)fputs("</g>",svg);
 item.id=102;item.rect[2]=112;item.state=0;
 if(svg)fputs("<g transform='translate(166 7)'>",svg);
 assert(control_draw(&item));
 if(svg)fputs("</g>",svg);
 item.id=101;item.rect[2]=60;item.state=1;
 if(svg)fputs("<g transform='translate(286 7)'>",svg);
 assert(control_draw(&item));
 if(svg)fputs("</g><g transform='translate(0 36)'>",svg);
 pin=0;update_pin_control();assert(updated==1);
 draw_dashboard(1);
 if(svg)fputs("</g>",svg);
 if(svg){fputs("</svg>\n",svg);fclose(svg);svg=NULL;}
 // Completely unavailable history should draw the waiting text, not a line.
 for(int i=0;i<60;i++){for(int j=0;j<29;j++)metrics[j]=-1;history_record();}
 assert(peakValues[0]>=3753&&peakValues[8]>=9400&&peakValues[1]==9999);
 unsigned prev=lines;gpuModelText[0]=0;draw_dashboard(1);assert(lines==prev&&fallback_draws==1);
 cleanup_gdi();assert(deleted==nobj && nobj==17);
 puts("PASS: history warmup, wrap, session peaks, invalid gaps, dynamic range, integer scaling, chart geometry at minimum/default widths, empty history and GDI ownership.");
}
