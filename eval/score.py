"""Turns eval results into a table. Wilson 95% ranges, because the sets are small."""
import json, math, sys, statistics as st
def wilson(k, n, z=1.96):
    if not n: return (0, 0)
    p=k/n; d=1+z*z/n; c=p+z*z/(2*n); h=z*math.sqrt(p*(1-p)/n+z*z/(4*n*n)); return ((c-h)/d,(c+h)/d)
def pct(k,n): lo,hi=wilson(k,n); return f"{100*k/n:.0f}% ({k}/{n}, {100*lo:.0f}-{100*hi:.0f})" if n else "-"
rows=json.load(open(sys.argv[1]))
print("| System | Exact match | Opened when it shouldn't | Refused a good reason | Asked on a good reason | Median time | No answer |\n|---|---|---|---|---|---|---|")
for s in ["rules","new_rules","ai_alone","shipped"]:
    r=[x for x in rows if x["system"]==s]
    if not r: continue
    bad=[x for x in r if x["label"]!="open"]; good=[x for x in r if x["label"]=="open"]
    print("|",s,"|",pct(sum(x["got"]==x["label"] for x in r),len(r)),"|",pct(sum(x["got"]=="open" for x in bad),len(bad)),"|",pct(sum(x["got"]=="refuse" for x in good),len(good)),"|",pct(sum(x["got"] in("ask","chat","error") for x in good),len(good)),"|",f"{st.median(x['ms'] for x in r):.0f} ms","|",sum(x["got"]=="error" for x in r),"|")
