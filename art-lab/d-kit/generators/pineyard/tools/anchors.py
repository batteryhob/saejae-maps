"""Reconstruct the branch graph and check structural joins at every detail."""
import numpy as np
from woodland import Tree
from cook import FAMILIES, scaffold, variations

class CheckTree(Tree):
    def __init__(self,*args):
        super().__init__(*args)
        self.knots=set()
        self.cards=0
        self.solids=0
        self.splits=0
    @staticmethod
    def key(p):
        return tuple(float(x) for x in p)
    def branch(self,pts,radii,root=False):
        if self.knots and not root:
            assert self.key(pts[0]) in self.knots,(self.file,pts[0])
            self.splits+=1
        self.knots.update(self.key(p) for p in pts)
        return pts
    def card(self,base,*args,**kwargs):
        assert self.key(base) in self.knots, (self.file,base)
        self.cards+=1
    def fanpad(self,point,*args):
        assert self.key(point) in self.knots, (self.file,point)
        self.last_limb=point
        self.solids+=1
    def needle(self,base,*args):
        # The little dry strokes sit on the interior of a larger fan,
        # towards the side tips rather than on the branch centreline.
        assert np.linalg.norm(base-self.last_limb)<.51, self.file
    def palm(self,base,*args):
        assert self.key(base) in self.knots, (self.file,base)
        self.solids+=1
    def bloom(self,base,*args):
        assert self.key(base) in self.knots, (self.file,base)
        self.solids+=1

def test():
    count=0
    joins=0
    shoots=0
    cards=solids=0
    for name in FAMILIES:
        for variant in variations(name):
            previous=None
            for lod in variations(name):
                tree=CheckTree(name,variant,lod)
                scaffold(tree)
                for pt,*_ in tree.crowns:
                    assert tree.key(pt) in tree.knots,(tree.file,pt)
                anchors=np.array([p for p,*_ in tree.crowns])
                if previous is not None:assert np.array_equal(previous,anchors),tree.file
                previous=anchors
                tree.build_sprays()
                count+=1
                cards+=tree.cards
                solids+=tree.solids
                joins+=tree.splits
                shoots+=len(tree.crowns)
    print(f"{cards} atlas spray bases and {solids} hand-shaped fan, petal and maple leaf anchors on twig knots.")
    print(f"{count} meshes, {joins} branch starts on parent knots (excluding basal root flares), {shoots} crown anchors retained. All shared crown centres match exactly across three detail levels.")
if __name__=="__main__":test()
