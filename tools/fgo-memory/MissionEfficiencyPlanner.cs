using System;using System.Collections.Generic;using System.Linq;

// Pure, deterministic planning. No game, filesystem or network access.
public static class FgoMissionEfficiencyPlanner {
 public sealed class Mission {public int Id,Remaining;public bool Required;}
 public sealed class Quest {public int Id,Ap,MaxRuns=-1;public bool Cleared;public Dictionary<int,int> Gains=new();}
 // BonusCompletions counts counter targets reached, not unlocks or receipts.
 public sealed class Rank {public int QuestId,Ap,TotalRuns,SoloRuns,BonusCompletions;public long TotalAp,SoloAp,BonusScore;public bool Cleared;}
 public sealed class Plan {public int QuestId,States;public long TotalAp;public string Basis="minimum-total-ap-then-runs-then-other-mission-progress";public Rank[] Rankings;}
 readonly struct Value {public readonly long Ap;public readonly int Runs;public Value(long ap,int runs){Ap=ap;Runs=runs;}}
 const long Infinity=long.MaxValue/4;
 sealed class Solver {
  public Mission[] Required;public Quest[] Quests;public int[] Bits;public int Limit;public int States;
  readonly Dictionary<string,Value> memo=new();
  public Value Solve(int[] remaining,ulong used){
   if(remaining.All(n=>n==0))return new Value(0,0);
   string key=string.Join(",",remaining)+"/"+used;if(memo.TryGetValue(key,out var known))return known;
   if(++States>Limit)throw new InvalidOperationException("Mission optimization state limit reached; no approximate selection");
   var best=new Value(Infinity,int.MaxValue);
   for(int i=0;i<Quests.Length;i++){
    if(Bits[i]>=0&&(used&(1UL<<Bits[i]))!=0)continue;
    int[] next=Advance(remaining,Quests[i]);if(next==null)continue;
    var tail=Solve(next,Bits[i]<0?used:used|(1UL<<Bits[i]));if(tail.Ap==Infinity)continue;
    long ap=checked(tail.Ap+Quests[i].Ap);int runs=checked(tail.Runs+1);
    if(ap<best.Ap||(ap==best.Ap&&runs<best.Runs))best=new Value(ap,runs);
   }
   memo[key]=best;return best;
  }
  public int[] Advance(int[] remaining,Quest quest){
   var next=new int[remaining.Length];bool changed=false;
   for(int j=0;j<next.Length;j++){quest.Gains.TryGetValue(Required[j].Id,out int gain);next[j]=Math.Max(0,remaining[j]-gain);changed|=next[j]<remaining[j];}
   return changed?next:null;
  }
 }
 public static Plan Calculate(Mission[] missions,Quest[] quests,int maxStates=250000){
  if(missions==null||quests==null||missions.Length>128||quests.Length>256||maxStates<1||maxStates>250000)throw new ArgumentException("Invalid mission optimization bounds");
  if(missions.Any(m=>m==null||m.Id<=0||m.Remaining<0||m.Remaining>1000000)||missions.Select(m=>m.Id).Distinct().Count()!=missions.Length)throw new ArgumentException("Invalid or duplicate mission objective");
  var required=missions.Where(m=>m.Required&&m.Remaining>0).ToArray();
  if(required.Length==0)return new Plan{QuestId=0,TotalAp=0,Rankings=Array.Empty<Rank>()};
  if(required.Length>8||required.Sum(m=>(long)m.Remaining)>1000)throw new InvalidOperationException("Mission optimization needs a larger exact model; no approximate selection");
  if(quests.Any(q=>q==null||q.Id<=0||q.Ap<0||q.Ap>1000000||q.MaxRuns!=1&&q.MaxRuns!=-1||q.Gains==null||q.Gains.Any(g=>g.Key<=0||g.Value<0||g.Value>1000000))||quests.Select(q=>q.Id).Distinct().Count()!=quests.Length)throw new ArgumentException("Invalid or duplicate mission quest");
  // A positive-cost quest with no required progress cannot improve this plan.
  var productive=quests.Where(q=>required.Any(m=>q.Gains.TryGetValue(m.Id,out int n)&&n>0)).OrderBy(q=>q.Id).ToArray();
  int finite=0;int[] bits=productive.Select(q=>q.MaxRuns==1?finite++:-1).ToArray();if(finite>20)throw new InvalidOperationException("Too many one-off mission quests for exact planning");
  var solver=new Solver{Required=required,Quests=productive,Bits=bits,Limit=maxStates};int[] start=required.Select(m=>m.Remaining).ToArray();var ranks=new List<Rank>();
  for(int i=0;i<productive.Length;i++){
   var q=productive[i];int[] next=solver.Advance(start,q);var tail=solver.Solve(next,bits[i]<0?0:1UL<<bits[i]);if(tail.Ap==Infinity)continue;
   var rank=new Rank{QuestId=q.Id,Ap=q.Ap,TotalAp=checked(q.Ap+tail.Ap),TotalRuns=checked(1+tail.Runs),Cleared=q.Cleared};
   int solo=0;bool possible=true;foreach(var m in required){q.Gains.TryGetValue(m.Id,out int gain);if(gain==0){possible=false;break;}solo=Math.Max(solo,(m.Remaining+gain-1)/gain);}
   rank.SoloRuns=possible&&(q.MaxRuns==-1||solo<=1)?solo:-1;rank.SoloAp=rank.SoloRuns<0?-1:checked((long)rank.SoloRuns*q.Ap);
   foreach(var m in missions.Where(m=>!m.Required&&m.Remaining>0)){
    q.Gains.TryGetValue(m.Id,out int gain);if(gain>=m.Remaining)rank.BonusCompletions++;
    rank.BonusScore+=1000000L*Math.Min(gain,m.Remaining)/m.Remaining;
   }
   ranks.Add(rank);
  }
  if(ranks.Count==0)throw new InvalidOperationException("No available quest plan satisfies the required missions");
  var ordered=ranks.OrderBy(r=>r.TotalAp).ThenBy(r=>r.TotalRuns).ThenByDescending(r=>r.BonusCompletions).ThenByDescending(r=>r.BonusScore).ThenByDescending(r=>r.Cleared).ThenBy(r=>r.QuestId).ToArray();
  return new Plan{QuestId=ordered[0].QuestId,TotalAp=ordered[0].TotalAp,Rankings=ordered,States=solver.States};
 }
}
