{**********************************************************}
{                                                          }
{     D7 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/iznoguuud/d7studio                }
{                                                          }
{**********************************************************}

unit Dialogs;

{ D7 Studio's Dialogs for Android programs: ShowMessage as Android's alert dialog. It does not wait: Android does
  not let the program's thread stop for a dialog. }

interface

procedure ShowMessage(const Msg: string);

implementation

uses
  AndroidApi;

procedure ShowMessage(const Msg: string);
begin
  JAlertDialogBuilder.Create(AndroidActivity).setMessage(Msg).setPositiveButton('OK', nil).show;
end;

end.