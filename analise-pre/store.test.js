import test from 'node:test';
import assert from 'node:assert/strict';
import {createPreAnalysisStore,preAnalysisStorageContract} from './store.js';

test('store usa somente tabela temporária',async()=>{
 const calls=[];
 const store=createPreAnalysisStore({request:async(path,options={})=>{calls.push({path,options});return {ok:true,data:[]}}});
 await store.list();
 assert.match(calls[0].path,/^pre_analysis_games\?/);
 assert.equal(calls.some(c=>/\bjogos\b/.test(c.path)),false);
 assert.equal(preAnalysisStorageContract.mayWriteDefinitiveGames,false);
});

test('importação valida e grava em lotes',async()=>{
 const calls=[];
 const store=createPreAnalysisStore({request:async(path,options={})=>{calls.push({path,options});return {ok:true,data:options.body||[]}}});
 const result=await store.importRows([{confronto:'A x B',campeonato:'Liga'}]);
 assert.equal(result.inserted,1);
 assert.equal(calls[0].path,'pre_analysis_games');
 assert.equal(calls[0].options.method,'POST');
 assert.equal(calls[0].options.body[0].status,'pendente');
});

test('exclusão exige confirmação e campeonato exato',async()=>{
 let callCount=0;
 const store=createPreAnalysisStore({request:async()=>{callCount++;return {ok:true,data:[]}}});
 await assert.rejects(store.deleteChampionship('Liga',false),/confirmação explícita/i);
 assert.equal(callCount,0);
 await store.deleteChampionship('Liga & Copa',true);
 assert.equal(callCount,1);
});

test('converte rodada numérica e ignora rótulo incompatível com coluna integer',async()=>{
 let payload;
 const store=createPreAnalysisStore({request:async(path,options={})=>{payload=options.body;return {ok:true,data:options.body||[]}}});
 await store.importRows([
  {confronto:'A x B',campeonato:'Liga',rodada:'12'},
  {confronto:'C x D',campeonato:'Liga',rodada:'Rodada 13'}
 ]);
 assert.equal(payload[0].rodada,12);
 assert.equal(payload[1].rodada,null);
});

test('avaliações ficam persistidas por filtro e incluem versão reconhecida pela tela',async()=>{
 const rows=[{id:7,dados_importados:{origem:'importacao',_pre_analysis_evaluations:{'2':{filterId:2,passed:false,reasons:['antiga']}}}}];
 const writes=[];
 const store=createPreAnalysisStore({request:async(path,options={})=>{
  if(path.startsWith('pre_analysis_games?select=id,dados_importados')) return {ok:true,data:rows};
  if(options.method==='PATCH'){writes.push(options.body);rows[0].dados_importados=options.body.dados_importados;return {ok:true,data:[]};}
  throw new Error('Chamada inesperada: '+path);
 }});
 await store.saveEvaluation({id:7},3,{passed:true,reasons:['atende'],filterSignature:'assinatura'});
 const saved=rows[0].dados_importados._pre_analysis_evaluations;
 assert.equal(saved['2'].passed,false);
 assert.equal(saved['3'].passed,true);
 assert.equal(saved['3'].evaluationVersion,'championship-guard-v1');
 assert.equal(rows[0].dados_importados.origem,'importacao');
 assert.equal(writes.length,1);
});
