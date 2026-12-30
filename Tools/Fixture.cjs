'use strict'
// Local UI fixture only. There is no real account service or signing key.
function fixture(){
  const claims={role:'anon',scope:'anonymous',is_anonymous:true,
    is_system_admin:false,project_id:'fixture',exp:4102444800}
  return {origin:'https://fixture.api.tcloudbasegateway.com',
    publicKey:'fixture.'+Buffer.from(JSON.stringify(claims)).toString('base64url')+'.invalid'}
}
if(require.main===module)process.stdout.write(JSON.stringify(fixture()))
module.exports=fixture
