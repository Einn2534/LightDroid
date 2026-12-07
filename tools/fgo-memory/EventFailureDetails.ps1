# Diagnostics only. Preserve the stop reason and capture the original native
# exception before any stop-screen inspection can fail independently.
function Get-FgoEventFailureDetails($Failure,[string]$Stage){
 $native=$Failure.Exception.GetBaseException()
 $details=@{stage=$Stage;reason=$native.Message;position=$Failure.InvocationInfo.PositionMessage;stack=$Failure.ScriptStackTrace;exceptionType=$native.GetType().FullName;nativeStack=$native.StackTrace}
 if($native.Data.Contains('FlowReadAddress') -and $native.Data.Contains('FlowReadLength')){
  $details.nativeRead=@{address=[string]$native.Data['FlowReadAddress'];length=[int]$native.Data['FlowReadLength']}
 }
 return $details
}
