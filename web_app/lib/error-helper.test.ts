import {test} from "node:test";
import assert from "node:assert/strict";
import {formatApiErrorMessage} from "./error-helper.ts";
test("API feedback keeps actionable field messages and omits field metadata",()=>{
 assert.equal(formatApiErrorMessage({statusCode:422,raw:{message:"Validation failed",errors:{title:["Isi judul cerita terlebih dahulu."],phone:{field:"device.passcode",message:"PIN harus berisi 4 sampai 8 angka."}}}}),"Isi judul cerita terlebih dahulu. PIN harus berisi 4 sampai 8 angka.");
});
test("API feedback hides SQL, HTML, JSON and network internals",()=>{
 for(const message of ["SQLSTATE 42703 pq: missing column","<!doctype html><html>gateway</html>","Unexpected token < in JSON", "ECONNREFUSED 127.0.0.1"]){
  const result=formatApiErrorMessage({statusCode:503,message}); assert.ok(result.includes("Layanan"));assert.ok(!result.includes(message));
 }
 assert.ok(formatApiErrorMessage(new TypeError("Failed to fetch")).includes("Periksa internetmu"));
});
test("API feedback distinguishes recoverable status and respects retry timing",()=>{
 for(const [code,part] of [[401,"Masuk kembali"],[403,"batas paket"],[409,"Bandingkan"],[413,"lebih kecil"],[422,"isian"],[500,"gangguan"]] as const) assert.ok(formatApiErrorMessage({statusCode:code}).includes(part));
 assert.ok(formatApiErrorMessage({statusCode:429,raw:{retry_after_seconds:12.2}}).includes("13 detik"));
 assert.equal(formatApiErrorMessage({statusCode:403,message:"Akun gratis dibatasi 3 episode. Aktifkan Author Pro untuk menambah episode."}),"Akun gratis dibatasi 3 episode. Aktifkan Author Pro untuk menambah episode.");
});
