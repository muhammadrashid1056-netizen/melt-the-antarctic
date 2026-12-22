from model2 import *
import sys
def mk(g3,g4,lens,flame,drill,lava):
    zones={1:dict(hp=10,spb=4.0,val=1.0,gate=0),2:dict(hp=90,spb=9.0,val=36,gate=2500),3:dict(hp=800,spb=8.0,val=3000,gate=g3),4:dict(hp=7200,spb=8.0,val=243000,gate=g4)}
    tools={"Lighter":(1,4,0,1,1.0),"Blowtorch":(3,6,750,1,1.0),"SolarLens":(*lens,2,1.0),"Flamethrower":(*flame,3,3.5),"PlasmaDrill":(*drill,4,2.2),"LavaCannon":(*lava,4,9.0)}
    # tuples: (dmg,hps,price)->need order (d,h,pr,uz,mf)
    return zones,tools
def fix(t):
    out={}
    for k,v in t.items():
        if len(v)==5 and isinstance(v[0],tuple): pass
        out[k]=v
    return out
def run(g3,g4,lens,flame,drill,lava,show=True):
    zones={1:dict(hp=10,spb=4.0,val=1.0,gate=0),2:dict(hp=90,spb=9.0,val=36,gate=2500),3:dict(hp=800,spb=8.0,val=3000,gate=g3),4:dict(hp=7200,spb=8.0,val=243000,gate=g4)}
    tools={"Lighter":(1,4,0,1,1.0),"Blowtorch":(3,6,750,1,1.0),
     "SolarLens":(lens[0],lens[1],lens[2],2,1.0),"Flamethrower":(flame[0],flame[1],flame[2],3,3.5),
     "PlasmaDrill":(drill[0],drill[1],drill[2],4,2.2),"LavaCannon":(lava[0],lava[1],lava[2],4,9.0)}
    g,tt,o,u,t=sim(zones,tools,uptime=1.0,trip=2.0,upg_frac=0.10,limit_min=600)
    if show:
        print(fmt(g));print({k:round(v/60,1) for k,v in tt.items()});print(o,u,round(t/60,1))
    return g,tt
if __name__=="__main__":
    run(30000,300000,(15,4,8000),(100,6,120000),(600,8,10000000),(800,3,100000000))
