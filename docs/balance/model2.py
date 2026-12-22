import math,sys,json
def sim(zones,tools,uptime=0.6,trip=6.0,upg_frac=0.10,limit_min=400):
    mw=0.0;t=0.0;zone=1;highest=1;mp=my=bp=0
    owned={"Lighter":1};gates={};tooltimes={}
    def eff(n,lv):
        d,h,pr,uz,mf=tools[n];return d*(1+0.15*(lv-1))*h*mf
    best=lambda: max(owned,key=lambda o:eff(o,owned[o]))
    zonekeys=sorted(zones)
    n_steps=0
    while t<limit_min*60 and n_steps<500000:
        n_steps+=1
        ch=True
        while ch:
            ch=False
            nxt=highest+1
            if nxt in zones and mw>=zones[nxt]['gate']:
                mw-=zones[nxt]['gate'];highest=nxt;zone=nxt;gates[nxt]=t;ch=True;continue
            for n,(d,h,pr,uz,mf) in tools.items():
                if n not in owned and highest>=uz and pr>0 and mw>=pr and eff(n,1)>eff(best(),owned[best()]):
                    mw-=pr;owned[n]=1;tooltimes[n]=t;ch=True
            for name,lvl,base in (("mp",mp,40),("my",my,40),("bp",bp,30)):
                if lvl<25 and math.floor(base*1.2**lvl)<=mw*upg_frac:
                    mw-=math.floor(base*1.2**lvl)
                    if name=="mp":mp+=1
                    elif name=="my":my+=1
                    else:bp+=1
                    ch=True
            b=best()
            if owned[b]<10:
                c=math.floor(max(tools[b][2],50)*1.2**(owned[b]-1))
                if c<=mw*upg_frac:
                    mw-=c;owned[b]+=1;ch=True
        b=best();z=zones[zone]
        dps=eff(b,owned[b])*(1+0.1*mp)
        tb=z['hp']/dps
        shards=z['spb']*(1+0.1*my)
        cap=50+10*bp
        t+=tb/uptime+trip*shards/cap
        mw+=shards*z['val']
        if highest==max(zones) and (t-gates.get(highest,0))>1800: break
    return gates,tooltimes,owned,(mp,my,bp),t
def fmt(g):
    prev=0;s=[]
    for k in sorted(g):
        s.append(f"zone{k-1}->{k}: gate at {g[k]/60:.1f} min (took {(g[k]-prev)/60:.1f})");prev=g[k]
    return "\n".join(s)
if __name__=="__main__":
    zones={1:dict(hp=10,spb=4.0,val=1.0,gate=0),2:dict(hp=90,spb=9.0,val=36,gate=2500),3:dict(hp=800,spb=8.0,val=3000,gate=30000),4:dict(hp=7200,spb=8.0,val=243000,gate=300000)}
    tools={"Lighter":(1,4,0,1,1.0),"Blowtorch":(3,6,750,1,1.0),"SolarLens":(15,4,8000,2,1.0),"Flamethrower":(100,6,120000,3,3.5),"PlasmaDrill":(600,8,10000000,4,2.2),"LavaCannon":(800,3,100000000,4,9.0)}
    g,tt,o,u,t=sim(zones,tools)
    print(fmt(g));print({k:v/60 for k,v in tt.items()});print(o,u)
