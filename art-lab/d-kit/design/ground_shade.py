"""Original tree and stone footprints used before the upland layer."""
import math
import numpy as np

def ground_shade(records,Xs,Zs,at):
 shape=Xs.shape
 can=np.zeros(shape,'f')
 contact=np.zeros(shape,'f')
 def shade(x,z,r,alpha,buf,stretch=1.):
  a,b=at(x,z)
  h=int(math.ceil(r*3.6))
  sel=np.s_[max(0,a-h):a+h+1,max(0,b-h):b+h+1]
  u=Xs[sel]-x;v=Zs[sel]-z
  rr=((.82*u+.57*v)**2+(.57*u-.82*v)**2*stretch)/(r*r)
  np.maximum(buf[sel],alpha*np.clip(1.-rr*.58,0.,1.)**1.5,out=buf[sel])
 for r in records:
  k,x,z,s,phi,_=r
  if k in ('slab','stream','shard'):
   shade(x,z,s*.55+.20,min(.94,s*.88),contact)
  else:
   shade(x,z,s*.94,.8,contact)
   shade(x+.98*s,z-1.42*s,(2.25 if k!='birch' else 1.65)*s,.82,can,.63)
   shade(x,z,2.8*s,.29,can)
 return can,contact
