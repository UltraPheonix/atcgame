const T=(x,y,s,z,c='var(--t)',a='middle',b=400,o='')=>`<text x="${x}" y="${y}" font-size="${z}" fill="${c}" text-anchor="${a}" font-weight="${b}" ${o}>${s}</text>`;
const PL=(x,y,r,c,k=1)=>`<path transform="translate(${x} ${y}) rotate(${r}) scale(${k})" fill="${c}" d="M0-22C2-22 3-18 3-13V-6L21 6V10L3 5V13L9 18V20.500L0 18.500L-9 20.500V18L-3 13V5L-21 10V6L-3-6V-13C-3-18-2-22 0-22Z" />`;
function field(M,W,H,opt={}){const x0=-2080,x1=2080,z0=-1010,z1=230,k=W/(x1-x0),kz=Math.min(k*1.95,H/(z1-z0)),ox=0,oz=(H-(z1-z0)*kz)/2,X=x=>ox+(x-x0)*k,Z=z=>oz+(z-z0)*kz;let h='';
 const line=(a,b,w,c)=>`<path d="M${X(a[0])} ${Z(a[1])}L${X(b[0])} ${Z(b[1])}" stroke="${c}" stroke-width="${w*k}" stroke-linecap="round" />`;
 h+=`<path d="M${X(-1370)} ${Z(-70)}H${X(1370)}" stroke="#15181a" stroke-width="${70*kz}" stroke-linecap="round" /><path d="M${X(-1370)} ${Z(-10)}H${X(1370)}V${Z(56)}H${X(-1370)}Z" fill="#15181a" />`;
 for(const e of M.edges)if(['taxi','entry','cross'].includes(e[3]))h+=line(M.nodes[e[0]],M.nodes[e[1]],56,'#212528');
 for(const [n,p] of Object.entries(M.pairs)){const occ=(opt.occ||{})[n];h+=`<path d="M${X(p.x0)} ${Z(p.z)}H${X(p.x1)}" stroke="${occ?'#4a3a22':'#353a3f'}" stroke-width="${108*k}" /><path d="M${X(p.x0+150)} ${Z(p.z)}H${X(p.x1-150)}" stroke="#8b9197" stroke-width="2" stroke-dasharray="${46*k*1.4} ${34*k*1.4}" />`;
  for(const s of [p.x0+30,p.x1-90])for(let i=-3;i<=3;i++)if(i)h+=`<rect x="${X(s)}" y="${Z(p.z)+i*4.200-1}" width="${60*k}" height="2" fill="#c9cdd1" />`;const [l,r]=n.split('/');const L=n=='09L/27R';h+=T(X(p.x0)-14,Z(p.z)+10,L?'09L':'09R',25,'var(--f)','end')+T(X(p.x1)+14,Z(p.z)+11,L?'27R':'27L',31,'var(--t)','start',700)}
 const t=M.terminal;h+=`<path d="M${X(t.x0)} ${Z(t.z0+6)}H${X(t.x1)}V${Z(t.z1)}H${X(230)}V${Z(t.z1+34)}H${X(-230)}V${Z(t.z1)}H${X(t.x0)}Z" fill="#2a2e32" />`;
 for(const s of M.stands){if(s[4]=='ga')continue;h+=`<path d="M${X(s[1])} ${Z(s[2]+6)}V${Z(s[2]-44)}" stroke="#3a4046" stroke-width="1.500" />`}
 return {h,X,Z,k}}
