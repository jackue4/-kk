"""看两个 pck 里指定的项 md5 一不一样 / 线上包里有没有某些项。用法：python -I pck_check.py <a.pck> <b.pck> [包内路径或子串…]"""
import importlib.util, sys
spec = importlib.util.spec_from_file_location("pck_diff", "_tasks/touch_cam/pck_diff.py")
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)
A = m.read_dir(sys.argv[1])[1]
B = m.read_dir(sys.argv[2])[1]
print("项数", len(A), len(B))
only_b = [p for p in B if p not in A]
diff = [p for p in B if p in A and A[p][2] != B[p][2]]
same = [p for p in B if p in A and A[p][2] == B[p][2]]
print("b 里新增 %d：" % len(only_b), only_b)
print("两边不同 %d：" % len(diff), diff)
print("两边相同 %d：" % len(same), same if len(same) < 12 else same[:12])
for k in sys.argv[3:]:
    hits = [p for p in A if k in p]
    print("a 里含「%s」的 %d 项" % (k, len(hits)), hits[:6])
