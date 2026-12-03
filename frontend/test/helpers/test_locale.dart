import 'package:au_reader/core/services/api_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

// These existing business-flow fixtures assert Indonesian copy explicitly.
// Product defaults and tests of English/locale switching are left untouched.
const indonesianTestLocale = Locale('id');
const testSupportedLocales = [Locale('en'), Locale('id')];
const testLocalizationsDelegates = GlobalMaterialLocalizations.delegates;

void setIndonesianTestPreferences([Map<String, Object> values = const {}]) {
  SharedPreferences.setMockInitialValues({
    'pref_language_code': 'id',
    ...values,
  });
  ApiService.setLanguageCode('id');
}
