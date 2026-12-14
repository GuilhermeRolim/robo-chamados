# ROBO DE CHAMADOS (somente leitura)
# Le chamados CONCLUIDOS da janela "Pesquisar Chamado" do Allegro e gera "Chamado 0001.txt"...
# com SISTEMA / PROBLEMA / SOLUCAO. Nunca clica em Assumir, Gravar, Fechar, Confirmar ou Nova Acao.
# So faz: duplo clique numa linha da lista de pesquisa e clique no botao de lupa "Chamado".
# PARADA DE EMERGENCIA: leve o mouse ate o canto superior esquerdo da tela.
# Nao use o mouse enquanto o robo trabalha.
param([string]$Modo = '', [int]$EsperaSeg = 0, [switch]$PararSeSemResposta)
Add-Type -AssemblyName UIAutomationClient
Add-Type -AssemblyName UIAutomationTypes
Add-Type -AssemblyName WindowsBase
Add-Type @"
using System;
using System.Runtime.InteropServices;
public class RoboMouse {
  [StructLayout(LayoutKind.Sequential)] public struct PT { public int X; public int Y; }
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern bool GetCursorPos(out PT p);
  [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint dx, uint dy, uint d, UIntPtr e);
  public static void Mover(int x, int y) {
    PT p; GetCursorPos(out p);
    for (int i = 1; i <= 12; i++) {
      SetCursorPos(p.X + (x - p.X) * i / 12, p.Y + (y - p.Y) * i / 12);
      mouse_event(0x1, 1, 0, 0, UIntPtr.Zero); mouse_event(0x1, unchecked((uint)-1), 0, 0, UIntPtr.Zero);
      System.Threading.Thread.Sleep(15);
    }
    SetCursorPos(x, y); System.Threading.Thread.Sleep(250);
  }
  public static void Click(int x, int y, int n) {
    Mover(x, y);
    for (int i = 0; i < n; i++) {
      mouse_event(2,0,0,0,UIntPtr.Zero); System.Threading.Thread.Sleep(40);
      mouse_event(4,0,0,0,UIntPtr.Zero); System.Threading.Thread.Sleep(90);
    }
  }
  public static void Wheel(int x, int y, int d) {
    SetCursorPos(x, y); System.Threading.Thread.Sleep(80);
    mouse_event(0x800, 0, 0, unchecked((uint)d), UIntPtr.Zero);
  }
  public static bool NoCanto() { PT p; GetCursorPos(out p); return p.X <= 4 && p.Y <= 4; }
}
"@
[void][RoboMouse]::SetProcessDPIAware()
Add-Type -AssemblyName System.Drawing
$gdi = [System.Drawing.Graphics]::FromHwnd([IntPtr]::Zero)
$Esc = [double]($gdi.DpiX / 96.0)
$gdi.Dispose()
if ($Esc -lt 1) { $Esc = 1.0 }
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
Add-Type -WarningAction SilentlyContinue -ReferencedAssemblies System.Windows.Forms,System.Drawing -TypeDefinition @"
using System;
using System.Windows.Forms;
public class PainelRobo : Form {
  public int Versao = 1;
  protected override bool ShowWithoutActivation { get { return true; } }
  protected override CreateParams CreateParams {
    get { CreateParams p = base.CreateParams; p.ExStyle |= 0x08000000; p.ExStyle |= 0x80; return p; }
  }
}
"@
$AE = [System.Windows.Automation.AutomationElement]
$TS = [System.Windows.Automation.TreeScope]
$CT = [System.Windows.Automation.ControlType]
$walker = [System.Windows.Automation.TreeWalker]::RawViewWalker
# enxerga a arvore completa (raw) nas buscas
$cr = New-Object System.Windows.Automation.CacheRequest
$cr.TreeFilter = [System.Windows.Automation.Automation]::RawViewCondition
[void]$cr.Activate()
$base = $PSScriptRoot; if (-not $base) { $base = (Get-Location).Path }
$arqEstado = Join-Path $base 'robo-estado.txt'      # SO NO SEU PC. Nao envie ao site.
$arqLog = Join-Path $base 'robo-log.txt'
function Log($m) {
    $l = (Get-Date -Format 'HH:mm:ss') + '  ' + $m
    Write-Host $l
    Add-Content -Path $arqLog -Value $l -Encoding UTF8
}
function Norm($s) {
    if ($null -eq $s) { return '' }
    $d = ([string]$s).Normalize([System.Text.NormalizationForm]::FormD)
    $sb = New-Object System.Text.StringBuilder
    foreach ($c in $d.ToCharArray()) {
        if ([System.Globalization.CharUnicodeInfo]::GetUnicodeCategory($c) -ne 'NonSpacingMark') { [void]$sb.Append($c) }
    }
    return $sb.ToString().Trim().ToUpperInvariant()
}
function CondId($v) { New-Object System.Windows.Automation.PropertyCondition($AE::AutomationIdProperty, $v) }
function CondNome($v) { New-Object System.Windows.Automation.PropertyCondition($AE::NameProperty, $v) }
function CondTipo($t) { New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty, $t) }
function Valor($el) {
    try {
        $p = $null
        if ($el.TryGetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern, [ref]$p)) { return [string]$p.Current.Value }
    } catch { }
    return [string]$el.Current.Name
}
$script:prazo = [datetime]::MaxValue
$script:pi = 0
$script:pn = 0
function Parar-Se-Pedido() {
    if ([RoboMouse]::NoCanto()) { throw 'PARADA: mouse no canto da tela.' }
    if ((Get-Date) -gt $script:prazo) { throw 'tempo esgotado neste chamado' }
    try { [System.Windows.Forms.Application]::DoEvents() } catch { }
}
function Fase($t, $feitosN = -1) {
    if ($script:pn -le 0) { return }
    $done = $(if ($feitosN -ge 0) { $feitosN } else { $script:pi - 1 })
    $pct = [int](100 * $done / $script:pn)
    Write-Progress -Activity 'Lendo chamados do Allegro' -Status ("" + $script:pi + " de " + $script:pn + " - " + $t) -PercentComplete $pct
    $eta = ''
    if ($done -gt 0) {
        $min = ((Get-Date) - $ini).TotalMinutes
        $eta = '  |  faltam ~' + [int][math]::Round($min / $done * ($script:pn - $done)) + ' min'
    }
    Painel-Set $pct ("" + $pct + "%") ("" + $done + " de " + $script:pn + " concluidos  |  gravados " + $ok + "  |  pulados " + $pulados) ($t + $eta)
}
function Prefixo($i, $n) {
    $pct = [int](100 * $i / [math]::Max($n, 1))
    $min = ((Get-Date) - $ini).TotalMinutes
    $falta = [int][math]::Round($min / [math]::Max($i, 1) * ($n - $i))
    return "[$i/$n $pct%  faltam ~$falta min]"
}
function Get-Main() {
    for ($t = 0; $t -lt 20; $t++) {
        foreach ($w in $AE::RootElement.FindAll($TS::Children, [System.Windows.Automation.Condition]::TrueCondition)) {
            try { if ($w.Current.Name -like '*Allegro*') { return $w } } catch { }
        }
        Start-Sleep -Milliseconds 1000
    }
    return $null
}
$script:termWins = @()
function Minimizar-Terminal {
    $script:termWins = @()
    foreach ($w in $AE::RootElement.FindAll($TS::Children, [System.Windows.Automation.Condition]::TrueCondition)) {
        try {
            $n = $w.Current.Name
            if ($n -like '*PowerShell*' -or $n -like '*Windows Terminal*' -or $n -like 'Prompt de Comando*') {
                $wp = $w.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern)
                if ($wp.Current.WindowVisualState -ne 'Minimized') { $wp.SetWindowVisualState('Minimized'); $script:termWins += $w }
            }
        } catch { }
    }
}
function Restaurar-Terminal {
    foreach ($w in $script:termWins) {
        try { $w.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).SetWindowVisualState('Normal') } catch { }
    }
    $script:termWins = @()
}
function Ponto-E-Do-Allegro($main, $x, $y) {
    try {
        $el = $AE::FromPoint((New-Object System.Windows.Point($x, $y)))
        return ($el.Current.ProcessId -eq $main.Current.ProcessId)
    } catch { return $true }
}
function Painel-Afastar($rect) {
    if ($null -eq $script:ui) { return }
    try {
        $f = $script:ui.f
        $wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
        $cands = @(
            @(($wa.Right - $f.Width - 12), ($wa.Bottom - $f.Height - 12)),
            @(($wa.Left + 12), ($wa.Bottom - $f.Height - 12)),
            @(($wa.Right - $f.Width - 12), ($wa.Top + 12)),
            @(($wa.Left + 12), ($wa.Top + 12)))
        foreach ($c in $cands) {
            $r = New-Object System.Drawing.Rectangle($c[0], $c[1], $f.Width, $f.Height)
            if (-not $r.IntersectsWith($rect)) { $f.Location = New-Object System.Drawing.Point($c[0], $c[1]); return }
        }
    } catch { }
}
function Garantir-Ponto($main, $x, $y) {
    if (Ponto-E-Do-Allegro $main $x $y) { return }
    try { $main.SetFocus() } catch { }
    Start-Sleep -Milliseconds 500
    if (Ponto-E-Do-Allegro $main $x $y) { return }
    $rd = New-Object System.Drawing.Rectangle(([int]$x - 400), ([int]$y - 400), 800, 800)
    Painel-Afastar $rd
    Minimizar-Terminal
    Start-Sleep -Milliseconds 700
    try { $main.SetFocus() } catch { }
    Start-Sleep -Milliseconds 400
    if (-not (Ponto-E-Do-Allegro $main $x $y)) { throw 'outra janela esta cobrindo a lista do Allegro (PowerShell ou outro programa). Mova ou minimize essa janela.' }
}
function Sobe($el, $n) { for ($i = 0; $i -lt $n; $i++) { $el = $walker.GetParent($el) }; return $el }
# ---- janela "Pesquisar Chamado": grade de resultados
function Get-Grade($main) {
    $h = $main.FindFirst($TS::Descendants, (CondId '[Column Header] cha_TipoChamado'))
    if ($null -eq $h) { return $null }
    if ($h.Current.IsOffscreen) { return $null }
    $t = Sobe $h 2
    if ($t.Current.ControlType -ne $CT::Tree) { return $null }
    return $t
}
function Get-Linhas($tree) {
    $res = New-Object System.Collections.Generic.List[object]
    $tr = $tree.Current.BoundingRectangle
    foreach ($di in $tree.FindAll($TS::Children, (CondTipo $CT::DataItem))) {
        $o = @{ Cod = ''; Status = ''; Problema = ''; Sistema = ''; Visivel = $false; X = 0; Y = 0 }
        foreach ($c in $di.FindAll($TS::Children, (CondTipo $CT::Edit))) {
            switch (Norm $c.Current.Name) {
                'CHAMADO'  { $o.Cod = (Valor $c).Trim() }
                'STATUS'   { $o.Status = (Valor $c).Trim() }
                'PROBLEMA' { $o.Problema = (Valor $c) }
                'SISTEMA'  { $o.Sistema = (Valor $c).Trim() }
            }
        }
        $r = $di.Current.BoundingRectangle
        if (-not $r.IsEmpty -and -not $di.Current.IsOffscreen -and ($r.Top + $r.Height / 2) -ge ($tr.Top + 34 * $Esc) -and ($r.Top + $r.Height / 2) -le ($tr.Bottom - 6 * $Esc)) {
            $o.Visivel = $true; $o.X = [int]($r.Left + 28 * $Esc); $o.Y = [int]($r.Top + $r.Height / 2)
        }
        if ($o.Cod) { $res.Add([pscustomobject]$o) }
    }
    return $res
}
function Rolar-Topo($tree) {
    $r = $tree.Current.BoundingRectangle
    for ($i = 0; $i -lt 12; $i++) { [RoboMouse]::Wheel([int]($r.Left + $r.Width / 2), [int]($r.Top + $r.Height / 2), 1200); Start-Sleep -Milliseconds 60 }
    Start-Sleep -Milliseconds 300
}
function Rolar-Baixo($tree, $ms = 350, $delta = -600) {
    $r = $tree.Current.BoundingRectangle
    [RoboMouse]::Wheel([int]($r.Left + $r.Width / 2), [int]($r.Top + $r.Height / 2), $delta)
    Start-Sleep -Milliseconds $ms
}
# ---- coleta de todos os chamados da lista
function Coletar-Lista($main) {
    $g = Get-Grade $main
    if ($null -eq $g) { return $null }
    $todos = [ordered]@{}
    Rolar-Topo $g
    $semNovo = 0; $passo = 0
    while ($semNovo -lt 2 -and $passo -lt 4000) {
        Parar-Se-Pedido
        $novos = 0
        foreach ($l in (Get-Linhas $g)) {
            if (-not $todos.Contains($l.Cod)) {
                $todos[$l.Cod] = [pscustomobject]@{ Cod = $l.Cod; Status = $l.Status; Sistema = $l.Sistema; Passo = $passo }
                $novos++
            }
        }
        if ($novos -eq 0) { $semNovo++ } else { $semNovo = 0 }
        Rolar-Baixo $g; $passo++
    }
    return @($todos.Values)
}
# ---- abrir um chamado pela lista (duplo clique)
function Esperar($cond, $seg) {
    $fim = (Get-Date).AddSeconds($seg)
    while ((Get-Date) -lt $fim) { Parar-Se-Pedido; $v = & $cond; if ($v) { return $v }; Start-Sleep -Milliseconds 250 }
    return $null
}
function Botao-Chamado($main) {
    foreach ($b in $main.FindAll($TS::Descendants, (CondNome 'Chamado'))) {
        if ($b.Current.ControlType -eq $CT::Button) {
            $r = $b.Current.BoundingRectangle
            if (-not $r.IsEmpty -and $r.Left -gt (1000 * $Esc) -and $r.Top -gt (300 * $Esc) -and $r.Top -lt (450 * $Esc) -and -not $b.Current.IsOffscreen) { return $b }
        }
    }
    return $null
}
function Abrir-Pesquisa($main) {
    if (Get-Grade $main) { return $true }
    $b = Botao-Chamado $main
    if ($null -eq $b) { return $false }
    $r = $b.Current.BoundingRectangle
    $bx = [int]($r.Left + $r.Width / 2); $by = [int]($r.Top + $r.Height / 2)
    Garantir-Ponto $main $bx $by
    [RoboMouse]::Click($bx, $by, 1)
    return [bool](Esperar { Get-Grade $main } 10)
}
# procura so a linha do chamado (le so a celula "Chamado" de cada linha)
$script:vistos = @()
function Achar-Linha($tree, $cod) {
    $tr = $tree.Current.BoundingRectangle
    $script:vistos = @()
    foreach ($di in $tree.FindAll($TS::Children, (CondTipo $CT::DataItem))) {
        $c = $null
        $p = $walker.GetFirstChild($di)
        if ($p -and (Norm $p.Current.Name) -eq 'CHAMADO') { $c = $p }
        else {
            foreach ($e in $di.FindAll($TS::Children, (CondTipo $CT::Edit))) {
                if ((Norm $e.Current.Name) -eq 'CHAMADO') { $c = $e; break }
            }
        }
        if ($null -eq $c) { continue }
        $v = (Valor $c).Trim()
        $script:vistos += $v
        if ($v -ne $cod) { continue }
        $r = $di.Current.BoundingRectangle
        if ($r.IsEmpty -or $di.Current.IsOffscreen) { continue }
        $cy = $r.Top + $r.Height / 2
        if ($cy -ge ($tr.Top + 34 * $Esc) -and $cy -le ($tr.Bottom - 6 * $Esc)) {
            return [pscustomobject]@{ X = [int]($r.Left + 28 * $Esc); Y = [int]$cy }
        }
    }
    return $null
}
function Clicar-Linha($main, $g, $alvo) {
    Garantir-Ponto $main $alvo.X $alvo.Y
    try { $g.SetFocus() } catch { }
    foreach ($dx in @(0, 120, 330)) {
        [RoboMouse]::Click(($alvo.X + $dx), $alvo.Y, 2)
        if (Esperar { -not (Get-Grade $main) } 3) { return $true }
    }
    Log ("   clique em " + $alvo.X + "," + $alvo.Y + " nao fechou a pesquisa")
    return $true
}
function Abrir-Chamado($main, $cod, $passo) {
    $g = Get-Grade $main
    if ($null -eq $g) { return $false }
    $gr = $g.Current.BoundingRectangle
    Garantir-Ponto $main ([int]($gr.Left + $gr.Width / 2)) ([int]($gr.Top + $gr.Height / 2))
    Rolar-Topo $g
    # aproxima rapido (sem esperar leitura) e termina devagar
    $rapido = [math]::Max($passo - 2, 0)
    for ($i = 0; $i -lt $rapido; $i++) { Rolar-Baixo $g 40 }
    Start-Sleep -Milliseconds 400
    for ($t = 0; $t -lt 40; $t++) {
        Parar-Se-Pedido
        $alvo = Achar-Linha $g $cod
        if ($alvo) { return (Clicar-Linha $main $g $alvo) }
        Rolar-Baixo $g 300 -360
    }
    # plano B: varre a lista inteira desde o topo
    Log '   linha nao apareceu na posicao esperada; varrendo a lista desde o topo...'
    Rolar-Topo $g
    for ($t = 0; $t -lt 120; $t++) {
        Parar-Se-Pedido
        $alvo = Achar-Linha $g $cod
        if ($alvo) { return (Clicar-Linha $main $g $alvo) }
        Rolar-Baixo $g 300 -360
    }
    $vz = @($script:vistos)
    Log ("   procurando " + $cod + "; ultima leitura: " + $vz.Count + " linhas" + $(if ($vz.Count -gt 0) { " (de " + $vz[0] + " a " + $vz[$vz.Count - 1] + ")" } else { '' }))
    return $false
}
function Print-Tela($nome) {
    try {
        Add-Type -AssemblyName System.Drawing
        Add-Type -AssemblyName System.Windows.Forms
        $b = [System.Windows.Forms.SystemInformation]::VirtualScreen
        $bmp = New-Object System.Drawing.Bitmap $b.Width, $b.Height
        $gr = [System.Drawing.Graphics]::FromImage($bmp)
        $gr.CopyFromScreen($b.Left, $b.Top, 0, 0, $bmp.Size)
        $bmp.Save((Join-Path $base $nome), [System.Drawing.Imaging.ImageFormat]::Png)
        $gr.Dispose(); $bmp.Dispose()
    } catch { }
}
# ---- leitura do chamado aberto
function Ler-Chamado($main, $cod) {
    # espera a janela da pesquisa fechar e o chamado carregar (rotulo com o numero)
    $ok = Esperar {
        $r2 = $null
        foreach ($pp in $main.FindAll($TS::Descendants, (CondNome $cod))) {
            if ($pp.Current.ControlType -eq $CT::Pane) {
                $rr = $pp.Current.BoundingRectangle
                if (-not $rr.IsEmpty -and $rr.Left -lt (500 * $Esc) -and $rr.Top -lt (300 * $Esc)) { $r2 = $pp }
            }
        }
        $r2
    } 12
    if (-not $ok) {
        $nPane = 0
        foreach ($pp in $main.FindAll($TS::Descendants, (CondNome $cod))) { $nPane++ }
        $gr2 = if (Get-Grade $main) { 'ainda aberta' } else { 'fechada' }
        Print-Tela ('robo-falha-' + $cod + '.png')
        throw ("chamado nao carregou (pesquisa " + $gr2 + "; elementos com o numero: " + $nPane + "; print: robo-falha-" + $cod + ".png)")
    }
    if (Get-Grade $main) { Log '   aviso: lista de pesquisa ainda aparece'}
    Start-Sleep -Milliseconds 700
    # Problema e Sistema: pela posicao dos rotulos
    $lp = $null; $ls = $null
    foreach ($p in $main.FindAll($TS::Descendants, (CondNome 'Problema'))) {
        $r = $p.Current.BoundingRectangle
        if ($p.Current.ControlType -eq $CT::Pane -and -not $r.IsEmpty -and $r.Top -gt (350 * $Esc) -and $r.Left -lt (500 * $Esc)) { $lp = $r }
    }
    foreach ($p in $main.FindAll($TS::Descendants, (CondNome 'Sistema'))) {
        $r = $p.Current.BoundingRectangle
        if ($p.Current.ControlType -eq $CT::Pane -and -not $r.IsEmpty -and $r.Top -gt (350 * $Esc) -and $r.Left -gt (700 * $Esc)) { $ls = $r }
    }
    if ($null -eq $lp -or $null -eq $ls) { throw 'rotulos Problema/Sistema nao encontrados' }
    $problema = ''; $sistema = ''
    foreach ($e in $main.FindAll($TS::Descendants, (CondTipo $CT::Edit))) {
        $r = $e.Current.BoundingRectangle
        if ($r.IsEmpty -or $r.Width -lt (300 * $Esc)) { continue }
        if ([math]::Abs($r.Left - $lp.Left) -lt (14 * $Esc) -and $r.Top -gt ($lp.Top + 6 * $Esc) -and $r.Top -lt ($lp.Top + 34 * $Esc)) { $problema = Valor $e; break }
    }
    foreach ($e in $main.FindAll($TS::Descendants, (CondTipo $CT::ComboBox))) {
        $r = $e.Current.BoundingRectangle
        if ($r.IsEmpty) { continue }
        if ([math]::Abs($r.Left - $ls.Left) -lt (14 * $Esc) -and $r.Top -gt ($ls.Top + 6 * $Esc) -and $r.Top -lt ($ls.Top + 34 * $Esc)) { $sistema = (Valor $e).Trim(); break }
    }
    # Acoes: grade com a coluna Descricao
    $h = $main.FindFirst($TS::Descendants, (CondId '[Column Header] acd_Descricao'))
    if ($null -eq $h) {
        # tenta selecionar a aba Acoes (apenas seleciona a aba, nao altera dados)
        $ti = $main.FindFirst($TS::Descendants, (CondId 'TabItem Key Acoes'))
        if ($ti) { try { $ti.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() } catch { } ; Start-Sleep -Milliseconds 600 }
        $h = $main.FindFirst($TS::Descendants, (CondId '[Column Header] acd_Descricao'))
    }
    if ($null -eq $h) { throw 'grade de acoes nao encontrada' }
    $tree = Sobe $h 2
    $acoes = New-Object System.Collections.Generic.List[object]
    foreach ($di in $tree.FindAll($TS::Children, (CondTipo $CT::DataItem))) {
        $ini = ''; $desc = ''
        foreach ($c in $di.FindAll($TS::Children, (CondTipo $CT::Edit))) {
            switch (Norm $c.Current.Name) {
                'INICIO'    { $ini = (Valor $c).Trim() }
                'DESCRICAO' { $desc = Valor $c }
            }
        }
        $dt = [datetime]::MinValue
        [void][datetime]::TryParseExact($ini, 'dd/MM/yyyy HH:mm', [System.Globalization.CultureInfo]::InvariantCulture, 'None', [ref]$dt)
        $acoes.Add([pscustomobject]@{ Ini = $dt; Desc = $desc })
    }
    return [pscustomobject]@{ Sistema = $sistema; Problema = $problema; Acoes = @($acoes | Sort-Object Ini) }
}
# ---- limpeza e mascara
function Mascarar($t) {
    if (-not $t) { return '' }
    $t = [regex]::Replace($t, '[\w.+-]+@[\w-]+(\.[\w-]+)+', '[removido]')
    $t = [regex]::Replace($t, '(?<!\d)\d{2}\.?\d{3}\.?\d{3}/?\d{4}-?\d{2}(?!\d)', '[removido]')
    $t = [regex]::Replace($t, '(?<!\d)\d{3}\.\d{3}\.\d{3}-\d{2}(?!\d)', '[removido]')
    $t = [regex]::Replace($t, '(?<!\d)\d{11}(?!\d)', '[removido]')
    $t = [regex]::Replace($t, '(\+?55\s?)?\(?\d{2}\)?[\s.-]?9?\d{4}[\s.-]\d{4}(?!\d)', '[removido]')
    $t = [regex]::Replace($t, '\(\d{2}\)\s?9?\d{4}\s?\d{4}(?!\d)', '[removido]')
    $t = [regex]::Replace($t, '(?<!\d)9?\d{4}-\d{4}(?!\d)', '[removido]')
    return $t
}
function Limpar-Texto($t) {
    if (-not $t) { return '' }
    $t = $t -replace "`r`n", "`n" -replace "`r", "`n"
    $t = [regex]::Replace($t, '[\x00-\x08\x0B\x0C\x0E-\x1F]', '')
    $linhas = $t -split "`n"
    $out = New-Object System.Collections.Generic.List[string]
    for ($i = 0; $i -lt $linhas.Count; $i++) {
        $l = $linhas[$i].TrimEnd()
        $n = Norm $l
        # modelo padrao sem informacao
        if ($n -match '^EVIDENCIAS ANEXADAS:?\s*(NENHUMA\.?)?$') {
            if ($n -notmatch 'NENHUMA' -and ($i + 1) -lt $linhas.Count -and (Norm $linhas[$i + 1]) -match '^NENHUMA\.?$') { $i++ }
            continue
        }
        if ($n -match '^O QUE EU FIZ PARA INVESTIGAR E ?/ ?OU CORRIGIR:?$') { continue }
        if ($n -match '^N ?[\\/] ?A\.?$') { continue }
        if ($n -match '^1 ?- ?CENARIO REPORTADO:?$') { continue }
        if ($n -match '^[23] ?- ?(QUEM E IMPACTADO|QUANDO COMECOU):?$') {
            $j = $i + 1
            while ($j -lt $linhas.Count -and -not $linhas[$j].Trim()) { $j++ }
            if ($j -lt $linhas.Count -and $linhas[$j].Trim().Length -le 40) { $i = $j }
            continue
        }
        $out.Add($l)
    }
    $r = ($out -join "`n")
    $r = [regex]::Replace($r, "`n{3,}", "`n`n").Trim()
    return Mascarar $r
}
function Montar-Texto($d, $sisLista) {
    $prob = Limpar-Texto $d.Problema
    $sol = New-Object System.Collections.Generic.List[string]
    foreach ($a in $d.Acoes) {
        $x = Limpar-Texto $a.Desc
        if ($x.Length -ge 20 -and (Norm $x) -ne (Norm $prob)) { $sol.Add($x) }
    }
    if ($prob.Length -lt 10 -or $sol.Count -eq 0) { return $null }
    $sis = Limpar-Texto $sisLista
    if (-not $sis -or $sis -match '^\d+$') { $sis = Limpar-Texto $d.Sistema }
    return ("SISTEMA: $sis`n`nPROBLEMA:`n$prob`n`nSOLUCAO:`n" + ($sol -join "`n`n") + "`n")
}
# ---- janela de progresso (canto inferior direito, nao rouba o foco)
$script:ui = $null
function Painel-Criar {
    try {
        $f = New-Object PainelRobo
        $f.Text = 'Robo de chamados'
        $f.FormBorderStyle = 'FixedToolWindow'
        $f.TopMost = $true
        $f.ShowInTaskbar = $false
        $f.StartPosition = 'Manual'
        $f.BackColor = [System.Drawing.ColorTranslator]::FromHtml('#121214')
        $f.ForeColor = [System.Drawing.ColorTranslator]::FromHtml('#E4E4E7')
        $f.ClientSize = New-Object System.Drawing.Size([int](340 * $Esc), [int](150 * $Esc))
        $wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
        $f.Location = New-Object System.Drawing.Point(($wa.Right - $f.Width - 12), ($wa.Bottom - $f.Height - 12))
        $mk = {
            param($x, $y, $w, $h, $fs, $bold, $cor)
            $l = New-Object System.Windows.Forms.Label
            $l.Location = New-Object System.Drawing.Point([int]($x * $Esc), [int]($y * $Esc))
            $l.Size = New-Object System.Drawing.Size([int]($w * $Esc), [int]($h * $Esc))
            $st = $(if ($bold) { [System.Drawing.FontStyle]::Bold } else { [System.Drawing.FontStyle]::Regular })
            $l.Font = New-Object System.Drawing.Font('Segoe UI', $fs, $st)
            $l.ForeColor = [System.Drawing.ColorTranslator]::FromHtml($cor)
            $f.Controls.Add($l)
            return $l
        }
        $lbPct = & $mk 14 8 310 40 22 $true '#9D7CF4'
        $pb = New-Object System.Windows.Forms.ProgressBar
        $pb.Location = New-Object System.Drawing.Point([int](14 * $Esc), [int](54 * $Esc))
        $pb.Size = New-Object System.Drawing.Size([int](312 * $Esc), [int](16 * $Esc))
        $pb.Minimum = 0; $pb.Maximum = 100
        $f.Controls.Add($pb)
        $lbInfo = & $mk 14 78 312 34 9 $false '#E4E4E7'
        $lbFase = & $mk 14 112 312 34 9 $false '#92929B'
        $btn = New-Object System.Windows.Forms.Button
        $btn.Text = 'OK'
        $btn.Location = New-Object System.Drawing.Point([int](14 * $Esc), [int](210 * $Esc))
        $btn.Size = New-Object System.Drawing.Size([int](312 * $Esc), [int](30 * $Esc))
        $btn.FlatStyle = 'Flat'
        $btn.BackColor = [System.Drawing.ColorTranslator]::FromHtml('#9D7CF4')
        $btn.ForeColor = [System.Drawing.ColorTranslator]::FromHtml('#0E0820')
        $btn.Visible = $false
        $btn.Add_Click({ try { $script:ui.f.Close() } catch { } })
        $f.Controls.Add($btn)
        $bSim = New-Object System.Windows.Forms.Button
        $bSim.Text = 'Continuar agora'
        $bSim.Location = New-Object System.Drawing.Point([int](14 * $Esc), [int](152 * $Esc))
        $bSim.Size = New-Object System.Drawing.Size([int](152 * $Esc), [int](30 * $Esc))
        $bSim.FlatStyle = 'Flat'
        $bSim.BackColor = [System.Drawing.ColorTranslator]::FromHtml('#9D7CF4')
        $bSim.ForeColor = [System.Drawing.ColorTranslator]::FromHtml('#0E0820')
        $bSim.Visible = $false
        $bSim.Add_Click({ $script:resp = 'continuar' })
        $f.Controls.Add($bSim)
        $bNao = New-Object System.Windows.Forms.Button
        $bNao.Text = 'Parar'
        $bNao.Location = New-Object System.Drawing.Point([int](174 * $Esc), [int](152 * $Esc))
        $bNao.Size = New-Object System.Drawing.Size([int](152 * $Esc), [int](30 * $Esc))
        $bNao.FlatStyle = 'Flat'
        $bNao.BackColor = [System.Drawing.ColorTranslator]::FromHtml('#27272B')
        $bNao.ForeColor = [System.Drawing.ColorTranslator]::FromHtml('#E4E4E7')
        $bNao.Visible = $false
        $bNao.Add_Click({ $script:resp = 'parar' })
        $f.Controls.Add($bNao)
        $script:ui = @{ f = $f; pct = $lbPct; pb = $pb; info = $lbInfo; fase = $lbFase; btn = $btn; sim = $bSim; nao = $bNao }
        $f.Show()
        [System.Windows.Forms.Application]::DoEvents()
    } catch { $script:ui = $null }
}
function Painel-Set($pct, $t1, $t2, $t3) {
    if ($null -eq $script:ui) { return }
    try {
        $script:ui.pct.Text = $t1
        $script:ui.pb.Value = [math]::Min(100, [math]::Max(0, [int]$pct))
        $script:ui.info.Text = $t2
        $script:ui.fase.Text = $t3
        $script:ui.f.Refresh()
        [System.Windows.Forms.Application]::DoEvents()
    } catch { }
}
$script:resp = ''
function Perguntar($falta, $seg, $lote) {
    $script:resp = ''
    $padrao = $(if ($script:Parar) { 'parar' } else { 'continuar' })
    if ($null -eq $script:ui) { return (-not $script:Parar) }
    $u = $script:ui
    try { [console]::Beep(880, 200) } catch { }
    try {
        $u.f.ClientSize = New-Object System.Drawing.Size([int](340 * $Esc), [int](192 * $Esc))
        $wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
        $u.f.Location = New-Object System.Drawing.Point(($wa.Right - $u.f.Width - 12), ($wa.Bottom - $u.f.Height - 12))
        $u.fase.Visible = $true
        $u.sim.Visible = $true; $u.nao.Visible = $true
        $fim = (Get-Date).AddSeconds($seg)
        $acao = $(if ($script:Parar) { 'para sozinho' } else { 'continua sozinho' })
        while (-not $script:resp -and (Get-Date) -lt $fim -and $u.f.Visible) {
            $rest = [int][math]::Ceiling(($fim - (Get-Date)).TotalSeconds)
            Painel-Set 100 'PAUSA' ('Lote de ' + $lote + ' concluido. Faltam ' + $falta + ' chamados.') ('Sem resposta, ' + $acao + ' em ' + $rest + ' s')
            Start-Sleep -Milliseconds 250
        }
    } catch { }
    try {
        $u.sim.Visible = $false; $u.nao.Visible = $false
        $u.f.ClientSize = New-Object System.Drawing.Size([int](340 * $Esc), [int](150 * $Esc))
        $wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
        $u.f.Location = New-Object System.Drawing.Point(($wa.Right - $u.f.Width - 12), ($wa.Bottom - $u.f.Height - 12))
    } catch { }
    $r = $(if ($script:resp) { $script:resp } else { $padrao })
    return ($r -eq 'continuar')
}
function Concluir($titulo, $msg, $verde) {
    Restaurar-Terminal
    Write-Progress -Activity 'Lendo chamados do Allegro' -Completed
    try { [console]::Beep(880, 250); [console]::Beep(1175, 350) } catch { }
    if ($null -eq $script:ui) {
        # sem janela de progresso: mostra no PowerShell
        Write-Host ''; Write-Host ('  ' + $titulo) -ForegroundColor Green
        foreach ($l in ($msg -split "`n")) { Write-Host ('  ' + $l) }
        return
    }
    try {
        $u = $script:ui
        $u.pct.Text = $titulo
        $u.pct.ForeColor = [System.Drawing.ColorTranslator]::FromHtml($(if ($verde) { '#4ADE80' } else { '#FACC15' }))
        if ($verde) { $u.pb.Value = 100 }
        $u.fase.Visible = $false
        $u.info.Location = New-Object System.Drawing.Point([int](14 * $Esc), [int](80 * $Esc))
        $u.info.Size = New-Object System.Drawing.Size([int](312 * $Esc), [int](124 * $Esc))
        $u.info.Text = ($msg -replace "`r", '') -replace "`n", "`r`n"
        $u.f.ClientSize = New-Object System.Drawing.Size([int](340 * $Esc), [int](252 * $Esc))
        $wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
        $u.f.Location = New-Object System.Drawing.Point(($wa.Right - $u.f.Width - 12), ($wa.Bottom - $u.f.Height - 12))
        $u.btn.Visible = $true
        $u.f.Refresh()
        # fica na tela ate voce clicar em OK (ou fechar a janela)
        while ($u.f.Visible) { [System.Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 120 }
    } catch { }
}

# ---- principal
Write-Host ''
Write-Host '=== ROBO DE CHAMADOS v14 (somente leitura) ==='
Write-Host 'Antes: abra o Allegro, clique na lupa "Chamado", ajuste periodo/Sistema,'
Write-Host 'clique em Pesquisar e deixe a LISTA de resultados na tela.'
Write-Host 'Nao use o mouse enquanto o robo roda. Parar: mouse no canto superior esquerdo.'
Write-Host ''
# ---- ajustes (ficam salvos em robo-config.txt, so no seu PC)
$arqCfg = Join-Path $base 'robo-config.txt'
$script:Tam = 300; $script:Espera = 120; $script:Parar = $false
if (Test-Path $arqCfg) {
    foreach ($l in (Get-Content $arqCfg -Encoding UTF8)) {
        $kv = $l -split '=', 2
        if ($kv.Count -eq 2) {
            switch ($kv[0].Trim()) {
                'Lote'   { if ($kv[1] -match '^\d+$' -and [int]$kv[1] -ge 1) { $script:Tam = [int]$kv[1] } }
                'Espera' { if ($kv[1] -match '^\d+$' -and [int]$kv[1] -ge 5) { $script:Espera = [int]$kv[1] } }
                'SemResposta' { $script:Parar = ($kv[1].Trim().ToUpper() -eq 'PARAR') }
            }
        }
    }
}
if ($PSBoundParameters.ContainsKey('EsperaSeg') -and $EsperaSeg -ge 5) { $script:Espera = $EsperaSeg }
if ($PararSeSemResposta) { $script:Parar = $true }
function Salvar-Config {
    $t = @('Lote=' + $script:Tam, 'Espera=' + $script:Espera, 'SemResposta=' + $(if ($script:Parar) { 'PARAR' } else { 'CONTINUAR' }))
    [System.IO.File]::WriteAllLines($arqCfg, $t, (New-Object System.Text.UTF8Encoding($false)))
}
function Menu-Ajustes {
    Write-Host ''
    Write-Host '--- AJUSTES (Enter mantem o valor atual) ---'
    $v = Read-Host ('Tamanho do lote: quantos chamados ler antes de pausar [' + $script:Tam + ']')
    if ($v -match '^\d+$' -and [int]$v -ge 1) { $script:Tam = [int]$v }
    $v = Read-Host ('Espera na pausa, em segundos, antes de decidir sozinho [' + $script:Espera + ']')
    if ($v -match '^\d+$' -and [int]$v -ge 5) { $script:Espera = [int]$v }
    $atual = $(if ($script:Parar) { 'P' } else { 'C' })
    $v = Read-Host ('Se ninguem responder na pausa: C = continuar sozinho, P = parar [' + $atual + ']')
    if ($v -match '^[cC]') { $script:Parar = $false } elseif ($v -match '^[pP]') { $script:Parar = $true }
    Salvar-Config
    Write-Host 'Ajustes salvos.'
}
if (-not $Modo) {
    while ($true) {
        Write-Host '  1 = TESTE (5 chamados, grava em Chamados-teste, nao marca como feitos)'
        Write-Host '  2 = LOTE COMPLETO (do zero: apaga o controle de feitos)'
        Write-Host '  3 = CONTINUAR de onde parou'
        Write-Host '  4 = AJUSTES (tamanho do lote, espera na pausa, o que fazer sem resposta)'
        Write-Host ('      atual: lote de ' + $script:Tam + ' | espera ' + $script:Espera + ' s | sem resposta: ' + $(if ($script:Parar) { 'parar' } else { 'continuar sozinho' }))
        $Modo = Read-Host 'Escolha 1, 2, 3 ou 4'
        if ($Modo -eq '4') { Menu-Ajustes; $Modo = ''; Write-Host ''; continue }
        break
    }
}
$modoN = switch ($Modo) { '1' { 'teste' } 'teste' { 'teste' } '2' { 'lote' } 'lote' { 'lote' } '3' { 'continuar' } 'continuar' { 'continuar' } default { '' } }
if (-not $modoN) { Write-Host 'Opcao invalida.'; exit 1 }
$pasta = Join-Path $base ($(if ($modoN -eq 'teste') { 'Chamados-teste' } else { 'Chamados' }))
New-Item -ItemType Directory -Force -Path $pasta | Out-Null
$feitos = @{}
if ($modoN -eq 'lote') {
    $c = Read-Host 'Isso recomeca do zero (nao apaga arquivos ja gerados, so o controle). Digite SIM'
    if ($c -ne 'SIM') { exit 0 }
    if (Test-Path $arqEstado) { Move-Item $arqEstado ($arqEstado + '.bak') -Force }
}
if ($modoN -ne 'teste' -and (Test-Path $arqEstado)) {
    foreach ($l in (Get-Content $arqEstado -Encoding UTF8)) { $p = $l -split ';'; if ($p.Count -ge 1 -and $p[0]) { $feitos[$p[0]] = $true } }
}
$prox = 1
foreach ($f in (Get-ChildItem $pasta -Filter 'Chamado *.txt' -ErrorAction SilentlyContinue)) {
    if ($f.BaseName -match '(\d+)$') { $n = [int]$Matches[1]; if ($n -ge $prox) { $prox = $n + 1 } }
}
Painel-Criar
Painel-Set 0 '0%' 'Lendo a lista de resultados...' 'isso leva alguns segundos'
$motivo = ''
try {
    $main = Get-Main
    if ($null -eq $main) { Log 'Janela do Allegro nao encontrada.'; Concluir 'NAO INICIOU' 'Janela do Allegro nao encontrada. Abra o Allegro e tente de novo.' $false; exit 1 }
    Log ('Lendo a lista de resultados (rolando a lista)... zoom da tela: ' + $Esc)
    $lista = Coletar-Lista $main
    $ultimoErro = ''
    if ($null -eq $lista -or $lista.Count -eq 0) { Log 'A janela "Pesquisar Chamado" com resultados nao esta aberta. Abra, pesquise e rode de novo.'; Concluir 'NAO INICIOU' 'A janela Pesquisar Chamado com resultados nao esta aberta. Abra, clique em Pesquisar e rode de novo.' $false; exit 1 }
    $elegiveis = @($lista | Where-Object { (Norm $_.Status) -eq 'CONCLUIDO' -and -not $feitos.ContainsKey($_.Cod) })
    Log ("Lista: " + $lista.Count + " chamados; concluidos ainda nao feitos: " + $elegiveis.Count)
    if ($modoN -eq 'teste') { $elegiveis = @($elegiveis | Select-Object -First 5) }
    $TamLote = $script:Tam
    # afasta a janela de progresso da lista do Allegro e minimiza o terminal (ele nao pode cobrir a lista)
    try {
        $gg = Get-Grade $main
        if ($gg) {
            $rr = $gg.Current.BoundingRectangle
            Painel-Afastar (New-Object System.Drawing.Rectangle(([int]$rr.Left - 30), ([int]$rr.Top - [int](320 * $Esc)), ([int]$rr.Width + 60), ([int]$rr.Height + [int](360 * $Esc))))
        }
    } catch { }
    Minimizar-Terminal
    $noLote = 0
    $ok = 0; $pulados = 0; $falhasSeguidas = 0; $i = 0; $ini = Get-Date
    foreach ($it in $elegiveis) {
        $i++
        Parar-Se-Pedido
        $script:pi = $i; $script:pn = $elegiveis.Count
        $script:prazo = (Get-Date).AddSeconds(240)
        try {
            $main = Get-Main
            if ($null -eq $main) { throw 'Allegro nao encontrado (fechou ou travou?)' }
            Fase 'abrindo a pesquisa'
            if (-not (Abrir-Pesquisa $main)) { throw 'nao consegui abrir a janela de pesquisa' }
            Fase 'procurando o chamado na lista'
            if (-not (Abrir-Chamado $main $it.Cod $it.Passo)) { throw 'linha do chamado nao encontrada na lista (refaca a pesquisa?)' }
            Fase 'lendo o chamado'
            $d = Ler-Chamado $main $it.Cod
            $txt = Montar-Texto $d $it.Sistema
            if ($null -eq $txt) {
                $pulados++; Log ((Prefixo $i $elegiveis.Count) + " pulado (sem problema ou sem solucao util)")
                if ($modoN -ne 'teste') { Add-Content $arqEstado ($it.Cod + ';-;pulado') -Encoding UTF8 }
            } else {
                $nome = 'Chamado ' + $prox.ToString('0000') + '.txt'
                [System.IO.File]::WriteAllText((Join-Path $pasta $nome), $txt, (New-Object System.Text.UTF8Encoding($false)))
                if ($modoN -ne 'teste') { Add-Content $arqEstado ($it.Cod + ';' + $prox + ';ok') -Encoding UTF8 }
                $prox++; $ok++
                Log ((Prefixo $i $elegiveis.Count) + " gravado: $nome")
            }
            $falhasSeguidas = 0
        } catch {
            if ($_.Exception.Message -like 'PARADA*') { throw }
            $falhasSeguidas++
            $ultimoErro = $_.Exception.Message
            Log ((Prefixo $i $elegiveis.Count) + " FALHA: " + $_.Exception.Message)
            if ($_.Exception.Message -like 'tempo esgotado*') { Print-Tela ('robo-tempo-' + $it.Cod + '.png') }
            if ($falhasSeguidas -ge 5) { Log 'Cinco falhas seguidas. Parando para voce conferir.'; $motivo = 'falhas'; break }
        }
        if ($i % 20 -eq 0) {
            $min = ((Get-Date) - $ini).TotalMinutes
            Log ("Ritmo: " + [math]::Round($i / [math]::Max($min, 0.1), 1) + " chamados/min; faltam ~" + [math]::Round(($elegiveis.Count - $i) / [math]::Max($i / [math]::Max($min, 0.1), 0.1)) + " min")
        }
        $script:prazo = [datetime]::MaxValue
        Fase 'proximo chamado...' $i
        Start-Sleep -Milliseconds 300
        $noLote++
        if ($modoN -ne 'teste' -and $noLote -ge $TamLote -and $i -lt $elegiveis.Count) {
            $falta = $elegiveis.Count - $i
            Log ("Lote de $TamLote concluido. Gravados ate agora: $ok. Faltam $falta chamados desta lista.")
            if (-not (Perguntar $falta $script:Espera $TamLote)) { Log 'Parado por voce (ou por falta de resposta). Rode de novo com a opcao 3 para continuar.'; $motivo = 'parado'; break }
            Log 'Continuando com o proximo lote.'
            $noLote = 0
        }
    }
    Log ("Fim. Gravados: $ok  Pulados: $pulados  Pasta: $pasta")
    $resumo = "Chamados na lista: " + $lista.Count + "`nLidos nesta execucao: " + $elegiveis.Count + "`nGravados: $ok`nPulados: $pulados`nPasta: $pasta"
    if ($motivo -eq 'falhas') { Concluir 'PARADO POR FALHAS' ($resumo + "`n`nCinco falhas seguidas. Ultimo erro: " + $ultimoErro + "`nConfira o Allegro (aberto? lista na tela? nada cobrindo?) e use a opcao 3.") $false }
    elseif ($motivo -eq 'parado') { Concluir 'PARADO' ($resumo + "`n`nRode de novo com a opcao 3 para continuar.") $false }
    else { Concluir 'CONCLUIDO' ($resumo + "`n`nProximo passo: envie a pasta Chamados pelo Enviar pasta do consulta.") $true }
} catch {
    Log ('Interrompido: ' + $_.Exception.Message + ' (rode de novo e escolha 3 para continuar)')
    Concluir 'INTERROMPIDO' ('Motivo: ' + $_.Exception.Message + "`nGravados ate agora: $ok`nRode de novo com a opcao 3 para continuar.") $false
}
